// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

//! Long random games against the server, with invariants checked after every
//! server tick.
//!
//! Each seed builds a server the way the replay tests do, with one to three
//! slots.  A slot connects a client through the crossbeam transport, plays a
//! game with a random or a placement-seeking input policy, and connects a new
//! client after the game ends by topping out, `EndGame`, a dropped link, a
//! graceful disconnect, or a heartbeat timeout after the client freezes.
//!
//! After every server update the harness takes a snapshot of each client's
//! entities.  It checks the snapshot on its own, checks the fixed update
//! against a model of gravity, lockdown, line clearing, scoring, and spawning,
//! and checks the input handling against a model of moves, hold swaps, and the
//! hard drop toggle.  The snapshot between the fixed update and the inputs
//! comes from an exclusive system ordered before `handle_input`.
//!
//! Bevy runs the observers of one event in the order of a hash of their
//! entities, so each seed spawns `seed % 8` empty entities before the game's
//! observers to try several orders, and the input model accepts every order.
//!
//! Environment variables:
//!
//! - `FUZZ_SEEDS` (200) and `FUZZ_SEED_BASE` (1): the seeds to play.
//! - `FUZZ_SHARD` (0) and `FUZZ_SHARDS` (1): play only the seeds of one shard.
//! - `FUZZ_ONLY_SEED`: play only this seed.
//! - `FUZZ_TICKS` (20000): server ticks per seed.
//! - `FUZZ_BUDGET_SECS` (540): start no seed after this many seconds.
//! - `FUZZ_SHRINK_SECS` (180): time to spend minimizing reproducers.
//! - `FUZZ_REPLAY`: replay a trace printed by an earlier run instead.

use std::cmp::Ordering;
use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::fmt;
use std::iter::{once, repeat_n, successors};
use std::net::{Ipv4Addr, SocketAddr};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::sync::atomic::{AtomicBool, Ordering::SeqCst};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};

use bevy::ecs::observer::Observer;
use bevy::prelude::*;
use bevy::time::common_conditions::on_timer;
use bevy::time::{Fixed, Time, TimeUpdateStrategy, Timer, TimerMode};
use common::board::{Block, LOCKDOWN_DURATION, LockdownTimer, ReceivedInput};
use common::config::{BagType, GameConfig};
use common::data::{
    ALL_TETROMINO_TYPES, Active, BOARD_HEIGHT, BOARD_WIDTH, Cell, HARD_DROP_GRAVITY, Hold,
    INVISIBLE_ROWS, Next, Obstacle, PrivateGameState, SOFT_DROP_GRAVITY, SharedGameState,
    Tetromino, get_tetromino,
};
use common::protocol::{Heartbeat, Input, InputChannel, Inputs, ProtocolPlugin};
use common::{FIXED_TIMESTEP_HZ, HEARTBEAT_INTERVAL};
use lightyear::connection::client::Disconnecting;
use lightyear::crossbeam::*;
use lightyear::prelude::client::RawClient;
use lightyear::prelude::server::*;
use lightyear::prelude::*;
use lightyear::websocket::prelude::WebSocketRuntime;

use crate::net::{
    ServerPlugin, disconnect_unresponsive_clients, handle_connected, handle_heartbeat,
    handle_input, handle_new_client,
};

/// Rows that can hold obstacles, including the invisible ones
const LINES: usize = (BOARD_HEIGHT + INVISIBLE_ROWS) as usize;
const WIDTH: i32 = BOARD_WIDTH as i32;
const FULL: u16 = (1 << BOARD_WIDTH) - 1;
const SPAWN_X: i32 = BOARD_WIDTH as i32 / 2 - 1;
const SPAWN_TOP: i32 = BOARD_HEIGHT as i32 - 1;
/// Offset of the next and hold windows from the origin
const SIDE: i32 = 2;
const MAX_KICKS: i32 = 4;
const MULTIPLIERS: [u32; 5] = [0, 40, 100, 300, 1200];
/// Names of `ALL_TETROMINO_TYPES`, in the same order
const TYPE_NAMES: [&str; 7] = ["S", "Z", "L", "J", "T", "O", "I"];

/// Ticks that an orphan may survive before it counts as a violation
const GRACE_TICKS: u32 = 2;
/// Ticks that `EndGame` or a graceful disconnect may take
const LEAVE_TICKS: u32 = 3;
/// Ticks a client plays before it may freeze, so it has sent a heartbeat
const FREEZE_AFTER: u32 = 200;
/// Ticks the server may take to drop a frozen client
const FREEZE_TICKS: u32 = 400;
const RECONNECT_TICKS: u64 = 150;
/// Number of observer orders to try, by spawning empty entities first
const SHIFTS: u64 = 8;
const P_KILL: f64 = 1.0 / 16_000.0;
const P_LEAVE: f64 = 1.0 / 16_000.0;
const P_FREEZE: f64 = 1.0 / 16_000.0;
const MAX_REPORTS: usize = 30;
const MAX_BOARDS: usize = 3;

const LEFT: u8 = 1;
const RIGHT: u8 = 1 << 1;
const DOWN: u8 = 1 << 2;
const ROTATE: u8 = 1 << 3;
const HOLD: u8 = 1 << 4;
const HARD_DROP: u8 = 1 << 5;
const END_GAME: u8 = 1 << 6;

const KEYS: [(u8, Input, &str); 7] = [
    (LEFT, Input::Left, "Left"),
    (RIGHT, Input::Right, "Right"),
    (DOWN, Input::Down, "Down"),
    (ROTATE, Input::Rotate, "Rotate"),
    (HOLD, Input::Hold, "Hold"),
    (HARD_DROP, Input::HardDrop, "HardDrop"),
    (END_GAME, Input::EndGame, "EndGame"),
];

static PANIC: Mutex<Option<String>> = Mutex::new(None);
static QUIET: AtomicBool = AtomicBool::new(false);
static LOGGING: AtomicBool = AtomicBool::new(false);
static WEBSOCKET_RUNTIME: OnceLock<WebSocketRuntime> = OnceLock::new();

// ---------------------------------------------------------------------------
// Randomness and inputs

/// SplitMix64, which stays the same across Rust and crate versions
#[derive(Clone, Debug)]
struct Rng(u64);

impl Rng {
    fn new(seed: u64) -> Rng {
        Rng(seed ^ 0x2545_f491_4f6c_dd1d)
    }

    fn next_u64(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let z = self.0;
        let z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        let z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        z ^ (z >> 31)
    }

    /// Uniform number in `0..n`, or 0 when `n` is 0
    fn below(&mut self, n: u64) -> u64 {
        if n == 0 { 0 } else { self.next_u64() % n }
    }

    fn chance(&mut self, p: f64) -> bool {
        ((self.next_u64() >> 11) as f64 / (1u64 << 53) as f64) < p
    }
}

fn inputs_of(keys: u8) -> Inputs {
    Inputs(
        KEYS.iter()
            .filter(|&&(bit, _, _)| keys & bit != 0)
            .map(|&(_, input, _)| input)
            .collect(),
    )
}

fn keys_of(inputs: &Inputs) -> u8 {
    KEYS.iter()
        .filter(|(_, input, _)| inputs.0.contains(input))
        .fold(0u8, |keys, &(bit, _, _)| keys | bit)
}

fn key_names(keys: u8) -> String {
    KEYS.iter()
        .filter(|&&(bit, _, _)| keys & bit != 0)
        .map(|&(_, _, name)| name)
        .collect::<Vec<_>>()
        .join("+")
}

fn parse_keys(text: &str) -> Option<u8> {
    text.split('+').try_fold(0u8, |keys, name| {
        KEYS.iter()
            .find(|&&(_, _, known)| known == name)
            .map(|&(bit, _, _)| keys | bit)
    })
}

// ---------------------------------------------------------------------------
// Geometry

type Rows = [u16; LINES];
type Shape = [(i32, i32); 4];

fn shifted(piece: Tetromino, dx: i32, dy: i32) -> Tetromino {
    let mut moved = piece;
    moved.shift(dx, dy);
    moved
}

fn rotated(piece: Tetromino) -> Tetromino {
    let mut turned = piece;
    turned.rotate();
    turned
}

fn in_board(cell: &Cell) -> bool {
    (0..WIDTH).contains(&cell.0) && (0..LINES as i32).contains(&cell.1)
}

fn rows_of<'a>(cells: impl IntoIterator<Item = &'a Cell>) -> Rows {
    cells
        .into_iter()
        .filter(|cell| in_board(cell))
        .fold([0; LINES], |mut rows, cell| {
            rows[cell.1 as usize] |= 1 << cell.0;
            rows
        })
}

/// Whether the piece is inside the board and clear of the obstacles
fn fits(piece: &Tetromino, rows: &Rows) -> bool {
    piece
        .cells
        .iter()
        .all(|cell| in_board(cell) && (rows[cell.1 as usize] & (1 << cell.0)) == 0)
}

fn center_cell(piece: &Tetromino) -> Cell {
    Cell(piece.center.0.floor() as i32, piece.center.1.floor() as i32)
}

/// Cells relative to the center, doubled so that they stay integers
fn shape(piece: &Tetromino) -> Shape {
    let mut cells = piece.cells.map(|cell| {
        (
            ((cell.0 as f32 - piece.center.0) * 2.0).round() as i32,
            ((cell.1 as f32 - piece.center.1) * 2.0).round() as i32,
        )
    });
    cells.sort();
    cells
}

fn canonical(index: usize) -> Tetromino {
    get_tetromino(ALL_TETROMINO_TYPES[index])
}

fn type_of(piece: &Tetromino) -> Option<usize> {
    (0..ALL_TETROMINO_TYPES.len()).find(|&index| canonical(index).color == piece.color)
}

fn preview_of(index: usize) -> Tetromino {
    shifted(canonical(index), SIDE, SIDE)
}

fn spawn_of(index: usize) -> Tetromino {
    let piece = canonical(index);
    shifted(piece, SPAWN_X, SPAWN_TOP - piece.bounds().top)
}

/// Type of a piece shown in the next window, which is never rotated
fn preview_type(piece: &Tetromino) -> Option<usize> {
    (0..ALL_TETROMINO_TYPES.len()).find(|&index| preview_of(index) == *piece)
}

fn is_spawn(piece: &Tetromino) -> bool {
    (0..ALL_TETROMINO_TYPES.len()).any(|index| spawn_of(index) == *piece)
}

/// Whether the piece is some rotation of the tetromino of its color
fn is_rotation(piece: &Tetromino) -> bool {
    type_of(piece).is_some_and(|index| {
        successors(Some(canonical(index)), |turned| Some(rotated(*turned)))
            .take(4)
            .any(|turned| shape(&turned) == shape(piece))
    })
}

fn is_held(piece: &Tetromino) -> bool {
    center_cell(piece) == Cell(SIDE, SIDE) && is_rotation(piece)
}

fn type_name(piece: &Tetromino) -> &'static str {
    type_of(piece).map_or("?", |index| TYPE_NAMES[index])
}

fn piece_text(piece: &Tetromino) -> String {
    format!(
        "{}{:?}c({}, {})",
        type_name(piece),
        piece.cells.map(|cell| (cell.0, cell.1)),
        piece.center.0,
        piece.center.1
    )
}

fn pieces_text(pieces: &[Tetromino]) -> String {
    format!(
        "[{}]",
        pieces.iter().map(piece_text).collect::<Vec<_>>().join(", ")
    )
}

fn actives_text(actives: &[(Entity, Tetromino)]) -> String {
    format!(
        "[{}]",
        actives
            .iter()
            .map(|(entity, piece)| format!("{entity:?} {}", piece_text(piece)))
            .collect::<Vec<_>>()
            .join(", ")
    )
}

fn timer_text(timer: &Timer) -> String {
    format!(
        "{:?}/{:?}{}",
        timer.elapsed(),
        timer.duration(),
        if timer.just_finished() {
            " finished"
        } else {
            ""
        }
    )
}

fn lockdown_text(lockdown: &Option<Timer>) -> String {
    lockdown.as_ref().map_or("none".to_string(), timer_text)
}

fn sorted_blocks(mut blocks: Vec<Block>) -> Vec<Block> {
    blocks.sort_by_key(|block| block.cell);
    blocks
}

fn actives_on_board(actives: &[(Entity, Tetromino)]) -> bool {
    actives
        .iter()
        .all(|(_, piece)| piece.cells.iter().all(in_board))
}

/// Whether the obstacles are inside the board and on distinct cells,
/// assuming that they are sorted by cell
fn obstacles_sane(blocks: &[Block]) -> bool {
    blocks.iter().all(|block| in_board(&block.cell))
        && blocks.windows(2).all(|pair| pair[0].cell != pair[1].cell)
}

fn obstacle_diff(expected: &[Block], actual: &[Block]) -> String {
    let missing: Vec<Cell> = expected
        .iter()
        .filter(|block| !actual.contains(block))
        .map(|block| block.cell)
        .collect();
    let extra: Vec<Cell> = actual
        .iter()
        .filter(|block| !expected.contains(block))
        .map(|block| block.cell)
        .collect();
    format!("missing {missing:?}, unexpected {extra:?}")
}

/// Delete the full rows and move the rows above them down by the number of
/// deleted rows below, returning the remaining blocks and the number of rows
fn clear_lines(blocks: &[Block]) -> (Vec<Block>, u32) {
    let rows = rows_of(blocks.iter().map(|block| &block.cell));
    let full: Vec<bool> = rows.iter().map(|&row| row == FULL).collect();
    let below: Vec<i32> = full
        .iter()
        .scan(0, |count, &is_full| {
            let drop = *count;
            *count += is_full as i32;
            Some(drop)
        })
        .collect();
    let kept = blocks
        .iter()
        .filter(|block| !full[block.cell.1 as usize])
        .map(|block| Block {
            cell: Cell(block.cell.0, block.cell.1 - below[block.cell.1 as usize]),
            color: block.color,
        })
        .collect();
    (
        sorted_blocks(kept),
        full.iter().filter(|&&is_full| is_full).count() as u32,
    )
}

// ---------------------------------------------------------------------------
// Snapshots

/// The shared game state of one client, copied out of the world
#[derive(Clone, Debug, PartialEq)]
struct StateView {
    score: u32,
    lines: u32,
    since: u32,
    level: u32,
    hard_drop: bool,
    gravity: u32,
    timer: Timer,
    interval: Duration,
}

impl StateView {
    fn of(state: &SharedGameState) -> StateView {
        StateView {
            score: state.score,
            lines: state.lines_cleared,
            since: state.lines_cleared_since_last_level,
            level: state.level,
            hard_drop: state.hard_drop,
            gravity: state.manual_drop_gravity,
            timer: state.gravity_timer.clone(),
            interval: state.drop_interval(),
        }
    }

    /// Score, lines cleared, lines toward the next level, and level
    fn progress(&self) -> (u32, u32, u32, u32) {
        (self.score, self.lines, self.since, self.level)
    }

    fn text(&self) -> String {
        format!(
            "score {} lines {} since {} level {} hard_drop {} gravity {} timer {}",
            self.score,
            self.lines,
            self.since,
            self.level,
            self.hard_drop,
            self.gravity,
            timer_text(&self.timer)
        )
    }
}

/// Every game entity of one owner
#[derive(Clone, Debug, Default)]
struct View {
    states: Vec<StateView>,
    privates: usize,
    lockdowns: Vec<Option<Timer>>,
    active: Vec<(Entity, Tetromino)>,
    next: Vec<Tetromino>,
    hold: Vec<Tetromino>,
    /// Sorted by cell
    obstacles: Vec<Block>,
    /// Pieces without exactly one role and blocks that are not obstacles
    strays: usize,
}

impl View {
    fn summary(&self) -> String {
        format!(
            "{} states, {} private states, {} lockdown timers, {} active, {} next, {} hold, {} obstacles, {} strays",
            self.states.len(),
            self.privates,
            self.lockdowns.len(),
            self.active.len(),
            self.next.len(),
            self.hold.len(),
            self.obstacles.len(),
            self.strays
        )
    }

    fn dump(&self) -> String {
        let obstacles = rows_of(self.obstacles.iter().map(|block| &block.cell));
        let active = rows_of(self.active.iter().flat_map(|(_, piece)| piece.cells.iter()));
        let board: Vec<String> = (0..LINES)
            .rev()
            .map(|y| {
                let row: String = (0..WIDTH)
                    .map(|x| match ((obstacles[y] >> x) & 1, (active[y] >> x) & 1) {
                        (1, 1) => 'X',
                        (1, _) => '#',
                        (_, 1) => '@',
                        _ => '.',
                    })
                    .collect();
                let mark = if y + 1 == BOARD_HEIGHT as usize {
                    "  <- top visible row"
                } else {
                    ""
                };
                format!("    {y:>2} |{row}|{mark}")
            })
            .collect();
        format!(
            "{}\n    state: {}\n    active: {}\n    next: {}\n    hold: {}\n    lockdown: {}\n    {}",
            board.join("\n"),
            self.states
                .iter()
                .map(StateView::text)
                .collect::<Vec<_>>()
                .join("; "),
            actives_text(&self.active),
            pieces_text(&self.next),
            pieces_text(&self.hold),
            self.lockdowns
                .iter()
                .map(lockdown_text)
                .collect::<Vec<_>>()
                .join("; "),
            self.summary()
        )
    }
}

/// Game entities of the server by owner, with the connected clients
#[derive(Clone, Debug, Default)]
struct Snapshot {
    views: BTreeMap<Entity, View>,
    links: BTreeSet<Entity>,
    /// Game entities without an owner
    unowned: BTreeSet<Entity>,
}

fn take_snapshot(
    states: Query<(&SharedGameState, &ControlledBy)>,
    privates: Query<&ControlledBy, With<PrivateGameState>>,
    lockdowns: Query<(&LockdownTimer, &ControlledBy)>,
    pieces: Query<(
        Entity,
        &Tetromino,
        Has<Active>,
        Has<Next>,
        Has<Hold>,
        &ControlledBy,
    )>,
    blocks: Query<(&Block, Has<Obstacle>, &ControlledBy)>,
    links: Query<Entity, With<ClientOf>>,
    unowned: Query<
        Entity,
        (
            Without<ControlledBy>,
            Or<(
                With<SharedGameState>,
                With<PrivateGameState>,
                With<LockdownTimer>,
                With<Tetromino>,
                With<Block>,
            )>,
        ),
    >,
) -> Snapshot {
    let mut views: BTreeMap<Entity, View> = BTreeMap::new();
    states.iter().for_each(|(state, owner)| {
        views
            .entry(owner.owner)
            .or_default()
            .states
            .push(StateView::of(state))
    });
    privates
        .iter()
        .for_each(|owner| views.entry(owner.owner).or_default().privates += 1);
    lockdowns.iter().for_each(|(lockdown, owner)| {
        views
            .entry(owner.owner)
            .or_default()
            .lockdowns
            .push(lockdown.0.clone())
    });
    pieces
        .iter()
        .for_each(|(entity, piece, active, next, hold, owner)| {
            let view = views.entry(owner.owner).or_default();
            match (active, next, hold) {
                (true, false, false) => view.active.push((entity, *piece)),
                (false, true, false) => view.next.push(*piece),
                (false, false, true) => view.hold.push(*piece),
                _ => view.strays += 1,
            }
        });
    blocks.iter().for_each(|(block, obstacle, owner)| {
        let view = views.entry(owner.owner).or_default();
        if obstacle {
            view.obstacles.push(*block)
        } else {
            view.strays += 1
        }
    });
    views
        .values_mut()
        .for_each(|view| view.obstacles.sort_by_key(|block| block.cell));
    Snapshot {
        views,
        links: links.iter().collect(),
        unowned: unowned.iter().collect(),
    }
}

/// Snapshot taken after the fixed update and before the inputs of a tick
#[derive(Resource, Default)]
struct Mid(Option<Snapshot>);

/// Inputs that reached the game in the current tick, by client
#[derive(Resource, Default)]
struct Received(Vec<(Entity, u8)>);

/// Fixed updates that ran in the current tick
#[derive(Resource, Default)]
struct FixedRuns(u32);

fn capture_mid(world: &mut World) {
    let snapshot = world
        .run_system_cached(take_snapshot)
        .expect("the snapshot system runs on the server world");
    world.resource_mut::<Mid>().0 = Some(snapshot);
}

fn record_input(trigger: On<ReceivedInput>, mut received: ResMut<Received>) {
    received.0.push((trigger.target, keys_of(&trigger.inputs)));
}

fn count_fixed_run(mut runs: ResMut<FixedRuns>) {
    runs.0 += 1;
}

// ---------------------------------------------------------------------------
// Server and clients

fn frame() -> Duration {
    Duration::from_secs_f64(1.0 / FIXED_TIMESTEP_HZ)
}

/// Runtime for the websocket plugins of every app.  Without it each app
/// creates a tokio runtime with a thread per core and leaks it, so a process
/// that builds thousands of apps runs out of threads.
fn websocket_runtime() -> WebSocketRuntime {
    WEBSOCKET_RUNTIME
        .get_or_init(WebSocketRuntime::default)
        .clone()
}

fn spawn_server_entity(mut commands: Commands) {
    let server = commands.spawn((DeltaManager::default(), RawServer)).id();
    commands.trigger(Start { entity: server });
    commands.entity(server).insert(Started);
}

/// Build the server like the replay tests do, without any client link, with
/// `shift` empty entities spawned before the game's observers
fn fuzz_server(cfg: GameConfig, shift: usize) -> App {
    let mut app = App::new();
    if !LOGGING.swap(true, SeqCst) {
        app.add_plugins(bevy::log::LogPlugin {
            level: bevy::log::Level::ERROR,
            filter: "error".to_string(),
            ..default()
        });
    }
    app.insert_resource(websocket_runtime())
        .add_plugins(ServerPlugins {
            tick_duration: frame(),
        })
        .insert_resource(cfg)
        .add_plugins(ProtocolPlugin)
        .add_systems(Startup, spawn_server_entity)
        .add_observer(handle_new_client)
        .add_observer(handle_connected)
        .add_systems(
            Update,
            (
                handle_input,
                handle_heartbeat,
                disconnect_unresponsive_clients.run_if(on_timer(HEARTBEAT_INTERVAL)),
            ),
        )
        .insert_resource(TimeUpdateStrategy::ManualDuration(frame()));
    (0..shift).for_each(|_| {
        app.world_mut().spawn_empty();
    });
    crate::build_app(&mut app);
    app.init_resource::<Mid>()
        .init_resource::<Received>()
        .init_resource::<FixedRuns>()
        .add_systems(FixedPostUpdate, count_fixed_run)
        .add_systems(Update, capture_mid.before(handle_input))
        .add_observer(record_input);
    app.finish();
    app.cleanup();
    app
}

/// Open a server-side link for a new client, as the replay tests do at
/// startup, with its own address so that every client has its own peer ID
fn open_link(world: &mut World, server: Entity, io: CrossbeamIo, port: u16) -> Entity {
    let address = SocketAddr::new(Ipv4Addr::LOCALHOST.into(), port);
    let link = world
        .spawn((
            Link::new(None),
            PingManager::new(PingConfig {
                ping_interval: Duration::default(),
            }),
            io,
            PeerAddr(address),
        ))
        .id();
    world.entity_mut(link).insert((LinkOf { server }, ClientOf));
    world.trigger(Start { entity: link });
    world.flush();
    link
}

#[derive(Resource, Clone)]
struct ClientIo(CrossbeamIo);

fn spawn_client_entity(mut commands: Commands, io: Res<ClientIo>) {
    let client = commands
        .spawn((
            Client::default(),
            RawClient,
            Link::new(None),
            io.0.clone(),
            ReplicationReceiver::default(),
        ))
        .id();
    commands.trigger(Connect { entity: client });
}

fn on_client_linked(trigger: On<Add, Linked>, mut commands: Commands) {
    commands
        .entity(trigger.entity)
        .insert((Connected, RemoteId(PeerId::Server)));
}

fn send_heartbeat(
    mut senders: Query<&mut MessageSender<Heartbeat>, (With<Client>, With<Connected>)>,
) {
    senders
        .iter_mut()
        .for_each(|mut sender| sender.send::<Heartbeat>(Heartbeat));
}

/// Build a client like the replay tests do, which only sends heartbeats and
/// the inputs that the harness gives it
fn fuzz_client(io: CrossbeamIo) -> App {
    use lightyear::prelude::client::ClientPlugins;

    let mut app = App::new();
    app.insert_resource(websocket_runtime())
        .add_systems(Startup, spawn_client_entity)
        .add_systems(Update, send_heartbeat.run_if(on_timer(HEARTBEAT_INTERVAL)))
        .add_observer(on_client_linked)
        .insert_resource(ClientIo(io))
        .add_plugins(ClientPlugins {
            tick_duration: frame(),
        })
        .insert_resource(TimeUpdateStrategy::ManualDuration(frame()))
        .add_plugins(ProtocolPlugin);
    app.finish();
    app.cleanup();
    app
}

/// Queue the inputs on the client, which sends them in its next update
fn send_keys(client: &mut App, keys: u8) -> bool {
    let world = client.world_mut();
    let mut senders =
        world.query_filtered::<&mut MessageSender<Inputs>, (With<Client>, With<Connected>)>();
    match senders.single_mut(world) {
        Ok(mut sender) => {
            sender.send::<InputChannel>(inputs_of(keys));
            true
        }
        Err(_) => false,
    }
}

/// Order in which the input observers run, by role
fn input_observer_order(world: &World) -> String {
    const ROLES: [(&str, &str); 5] = [
        ("handle_user_input", "move"),
        ("swap_hold", "hold"),
        ("update_hard_drop", "drop"),
        ("game_over_on_esc", "esc"),
        ("record_input", "record"),
    ];
    let observers = world
        .event_key::<ReceivedInput>()
        .and_then(|key| world.observers().try_get_observers(key));
    let Some(observers) = observers else {
        return "none".to_string();
    };
    observers
        .global_observers()
        .keys()
        .map(|&entity| {
            let name = world
                .get::<Observer>(entity)
                .map(|observer| observer.system_name().to_string())
                .unwrap_or_default();
            ROLES
                .iter()
                .find(|&&(needle, _)| name.contains(needle))
                .map_or(name.clone(), |&(_, role)| role.to_string())
        })
        .collect::<Vec<_>>()
        .join(",")
}

// ---------------------------------------------------------------------------
// Players

#[derive(Clone, Copy, Debug)]
enum Policy {
    /// Random subsets of keys at random intervals
    Random { gap: u64, end_game: f64 },
    /// Rotate and move toward a good placement, then drop, with some noise.
    /// A steady bot never ends its game, disconnects, or freezes, so that its
    /// game reaches higher levels.
    Bot {
        gap: u64,
        noise: f64,
        end_game: f64,
        steady: bool,
        /// Keep the rightmost column empty for clears of three or four rows
        well: bool,
    },
}

impl Policy {
    /// Pick the policy of a new client.  Only slot 0 hosts steady bots, so
    /// that the other slots keep connecting and disconnecting clients.
    fn pick(rng: &mut Rng, slot: usize) -> Policy {
        const GAPS: [u64; 8] = [1, 2, 3, 5, 8, 16, 32, 64];
        if slot == 0 && rng.chance(0.3) {
            Policy::Bot {
                gap: 1,
                noise: 0.0,
                end_game: 0.0,
                steady: true,
                well: rng.chance(0.5),
            }
        } else if rng.chance(0.4) {
            Policy::Bot {
                gap: 1 + rng.below(3),
                noise: [0.0, 0.02, 0.1][rng.below(3) as usize],
                end_game: [0.0005, 0.002][rng.below(2) as usize],
                steady: false,
                well: rng.chance(0.5),
            }
        } else {
            Policy::Random {
                gap: GAPS[rng.below(GAPS.len() as u64) as usize],
                end_game: [0.0, 0.0005, 0.003][rng.below(3) as usize],
            }
        }
    }

    fn gap(self) -> u64 {
        match self {
            Policy::Random { gap, .. } | Policy::Bot { gap, .. } => gap,
        }
    }

    fn steady(self) -> bool {
        matches!(self, Policy::Bot { steady: true, .. })
    }
}

fn random_keys(rng: &mut Rng, end_game: f64) -> u8 {
    const WEIGHTS: [(u8, f64); 6] = [
        (LEFT, 0.3),
        (RIGHT, 0.3),
        (DOWN, 0.35),
        (ROTATE, 0.3),
        (HOLD, 0.08),
        (HARD_DROP, 0.08),
    ];
    let keys = WEIGHTS
        .iter()
        .filter(|&&(_, p)| rng.chance(p))
        .fold(0u8, |keys, &(key, _)| keys | key);
    let keys = if keys == 0 { DOWN } else { keys };
    if rng.chance(end_game) {
        keys | END_GAME
    } else {
        keys
    }
}

/// Placement that a bot works toward for one piece
#[derive(Clone, Copy, Debug)]
struct Plan {
    piece: Entity,
    color: Color,
    target: Tetromino,
    tries: u32,
}

fn landed(piece: Tetromino, rows: &Rows) -> Tetromino {
    successors(Some(piece), |current| {
        Some(shifted(*current, 0, -1)).filter(|lower| fits(lower, rows))
    })
    .last()
    .unwrap_or(piece)
}

/// Board heuristic: cleared rows, total height, holes, and bumpiness.  With
/// `well`, the rightmost column stays empty until a piece clears three or four
/// rows there.
fn evaluate(piece: &Tetromino, rows: &Rows, well: bool) -> f64 {
    let placed = piece
        .cells
        .iter()
        .filter(|cell| in_board(cell))
        .fold(*rows, |mut rows, cell| {
            rows[cell.1 as usize] |= 1 << cell.0;
            rows
        });
    let cleared = placed.iter().filter(|&&row| row == FULL).count();
    let kept: Vec<u16> = placed.iter().copied().filter(|&row| row != FULL).collect();
    let heights: Vec<i32> = (0..WIDTH)
        .map(|x| {
            kept.iter()
                .rposition(|&row| ((row >> x) & 1) == 1)
                .map_or(0, |y| y as i32 + 1)
        })
        .collect();
    let holes: i32 = (0..WIDTH)
        .map(|x| {
            (0..heights[x as usize])
                .filter(|&y| ((kept[y as usize] >> x) & 1) == 0)
                .count() as i32
        })
        .sum();
    let stack = if well {
        &heights[..heights.len() - 1]
    } else {
        &heights[..]
    };
    let bumps: i32 = stack.windows(2).map(|pair| (pair[0] - pair[1]).abs()).sum();
    let total: i32 = stack.iter().sum();
    let base = -0.51 * total as f64 - 0.36 * holes as f64 - 0.18 * bumps as f64;
    if well {
        let in_well = kept
            .iter()
            .filter(|&&row| ((row >> (WIDTH - 1)) & 1) == 1)
            .count();
        let clear_bonus = [0.0, -1.0, -0.5, 5.0, 10.0][cleared.min(4)];
        // Clear anything when the stack gets high
        let rescue = if stack.iter().max().is_some_and(|&height| height > 14) {
            2.28 * cleared as f64
        } else {
            0.0
        };
        base - 4.0 * in_well as f64 + clear_bonus + rescue
    } else {
        base + 0.76 * cleared as f64
    }
}

fn best_placement(active: &Tetromino, obstacles: &[Block], well: bool) -> Tetromino {
    let rows = rows_of(obstacles.iter().map(|block| &block.cell));
    successors(Some(*active), |turned| Some(rotated(*turned)))
        .take(4)
        .flat_map(|turned| (-WIDTH..=WIDTH).map(move |dx| shifted(turned, dx, 0)))
        .filter(|candidate| fits(candidate, &rows))
        .map(|candidate| {
            let down = landed(candidate, &rows);
            (evaluate(&down, &rows, well), down)
        })
        .max_by(|a, b| a.0.total_cmp(&b.0))
        .map_or(*active, |(_, down)| down)
}

fn left_edge(piece: &Tetromino) -> i32 {
    piece.cells.iter().map(|cell| cell.0).min().unwrap_or(0)
}

fn bot_move(active: &Tetromino, plan: &Plan, view: &View) -> u8 {
    let rows = rows_of(view.obstacles.iter().map(|block| &block.cell));
    let resting = !fits(&shifted(*active, 0, -1), &rows);
    let soft = view.states.first().is_some_and(|state| !state.hard_drop);
    let drop = if soft { DOWN | HARD_DROP } else { DOWN };
    if resting {
        // Wait for the lock, since the server applies inputs after the fixed
        // update, so an input in the tick of the lock moves the next piece
        0
    } else if plan.tries > 30 {
        drop
    } else if shape(active) != shape(&plan.target) {
        ROTATE
    } else {
        match left_edge(active).cmp(&left_edge(&plan.target)) {
            Ordering::Less => RIGHT,
            Ordering::Greater => LEFT,
            Ordering::Equal => drop,
        }
    }
}

fn bot_keys(
    view: Option<&View>,
    plan: Option<Plan>,
    rng: &mut Rng,
    noise: f64,
    end_game: f64,
    well: bool,
) -> (u8, Option<Plan>) {
    let Some((view, &(entity, active))) =
        view.and_then(|view| view.active.first().map(|first| (view, first)))
    else {
        return (0, plan);
    };
    if rng.chance(end_game) {
        return (END_GAME, plan);
    }
    if rng.chance(noise) {
        return (random_keys(rng, 0.0), plan);
    }
    match plan.filter(|plan| plan.piece == entity && plan.color == active.color) {
        None if rng.chance(0.05) => (HOLD, None),
        None => {
            let plan = Plan {
                piece: entity,
                color: active.color,
                target: best_placement(&active, &view.obstacles, well),
                tries: 1,
            };
            (bot_move(&active, &plan, view), Some(plan))
        }
        Some(plan) => (
            bot_move(&active, &plan, view),
            Some(Plan {
                tries: plan.tries + 1,
                ..plan
            }),
        ),
    }
}

// ---------------------------------------------------------------------------
// Models and checks

type Found = Vec<(&'static str, String)>;

fn state_findings(state: &StateView) -> Found {
    let gravity = if state.hard_drop {
        HARD_DROP_GRAVITY
    } else {
        SOFT_DROP_GRAVITY
    };
    let duration = state.timer.duration();
    let interval_ok = duration == state.interval
        || (state.level == 0 && duration == SharedGameState::initial_drop_interval());
    [
        (state.gravity != gravity).then(|| {
            (
                "hard_drop_gravity",
                format!(
                    "manual drop gravity {} with hard drop {}",
                    state.gravity, state.hard_drop
                ),
            )
        }),
        (!interval_ok).then(|| {
            (
                "gravity_interval",
                format!(
                    "gravity timer duration {duration:?} at level {}, expected {:?}",
                    state.level, state.interval
                ),
            )
        }),
        (state.since >= (state.level + 1) * 10).then(|| {
            (
                "level_progress",
                format!(
                    "{} lines toward the next level at level {}",
                    state.since, state.level
                ),
            )
        }),
    ]
    .into_iter()
    .flatten()
    .collect()
}

/// Checks of one client's entities at the end of a tick
fn static_findings(view: &View, running: bool) -> Found {
    let counts = [
        ("count_state", view.states.len()),
        ("count_private", view.privates),
        ("count_lockdown", view.lockdowns.len()),
        ("count_active", view.active.len()),
        ("count_next", view.next.len()),
        ("count_hold", view.hold.len()),
    ];
    let active_cells = || view.active.iter().flat_map(|(_, piece)| piece.cells.iter());
    let outside: Vec<Cell> = active_cells()
        .chain(view.obstacles.iter().map(|block| &block.cell))
        .filter(|cell| !in_board(cell))
        .copied()
        .collect();
    let occupied: BTreeSet<Cell> = view.obstacles.iter().map(|block| block.cell).collect();
    let overlap: Vec<Cell> = active_cells()
        .filter(|cell| occupied.contains(*cell))
        .copied()
        .collect();
    let duplicates: Vec<Cell> = view
        .obstacles
        .windows(2)
        .filter(|pair| pair[0].cell == pair[1].cell)
        .map(|pair| pair[0].cell)
        .collect();
    let rows = rows_of(view.obstacles.iter().map(|block| &block.cell));
    let full: Vec<usize> = (0..LINES).filter(|&y| rows[y] == FULL).collect();
    let incomplete = running
        && (view.states.len() != 1
            || view.privates != 1
            || view.lockdowns.len() != 1
            || view.active.len() != 1
            || view.next.len() != 1);
    let checks = [
        (view.strays > 0).then(|| {
            (
                "piece_role",
                format!("{} pieces or blocks without exactly one role", view.strays),
            )
        }),
        incomplete.then(|| {
            (
                "game_running",
                format!("a running game has {}", view.summary()),
            )
        }),
        (!outside.is_empty()).then(|| ("bounds", format!("cells outside the board: {outside:?}"))),
        (!overlap.is_empty()).then(|| {
            (
                "overlap",
                format!("the active piece overlaps obstacles at {overlap:?}"),
            )
        }),
        (!duplicates.is_empty()).then(|| {
            (
                "duplicate_obstacle",
                format!("several obstacles on {duplicates:?}"),
            )
        }),
        (!full.is_empty()).then(|| {
            (
                "full_row",
                format!("full rows survived line clearing: {full:?}"),
            )
        }),
        view.active
            .iter()
            .find(|(_, piece)| !is_rotation(piece))
            .map(|(_, piece)| {
                (
                    "piece_shape",
                    format!("active piece {} is not a tetromino", piece_text(piece)),
                )
            }),
        view.next
            .iter()
            .find(|piece| preview_type(piece).is_none())
            .map(|piece| {
                (
                    "next_preview",
                    format!(
                        "next piece {} is not an unrotated tetromino in the side window",
                        piece_text(piece)
                    ),
                )
            }),
        view.hold.iter().find(|piece| !is_held(piece)).map(|piece| {
            (
                "hold_preview",
                format!(
                    "held piece {} is not a tetromino centered in the side window",
                    piece_text(piece)
                ),
            )
        }),
    ];
    counts
        .iter()
        .filter(|&&(_, count)| count > 1)
        .map(|&(kind, count)| {
            (
                kind,
                format!("{count} entities of this kind for one client"),
            )
        })
        .chain(checks.into_iter().flatten())
        .chain(view.states.iter().flat_map(state_findings))
        .collect()
}

/// What a fixed update did to a client, according to the model
#[derive(Clone, Copy, Debug, Default)]
struct FixedEvent {
    locked: bool,
    lines: u32,
    topout: bool,
}

/// Score, lines, lines toward the next level, and level after clearing
/// `lines` rows
fn scored(state: &StateView, lines: u32) -> (u32, u32, u32, u32) {
    let score =
        state.score + MULTIPLIERS.get(lines as usize).copied().unwrap_or(0) * (state.level + 1);
    let since = state.since + lines;
    let needed = (state.level + 1) * 10;
    if since >= needed {
        (score, state.lines + lines, since - needed, state.level + 1)
    } else {
        (score, state.lines + lines, since, state.level)
    }
}

/// Check a fixed update against the model, or return `None` when the state
/// before it is too broken to model
fn check_fixed(pre: &View, mid: Option<&View>, dt: Duration) -> Option<(Found, FixedEvent)> {
    let modelable = pre.states.len() == 1
        && pre.lockdowns.len() == 1
        && pre.active.len() <= 1
        && pre.next.len() <= 1
        && pre.hold.len() <= 1
        && actives_on_board(&pre.active)
        && obstacles_sane(&pre.obstacles);
    if !modelable {
        return None;
    }
    Some(match pre.active.first() {
        None => (first_spawn(pre, mid), FixedEvent::default()),
        Some(&(entity, piece)) => fixed_step(pre, entity, piece, mid, dt),
    })
}

fn first_spawn(pre: &View, mid: Option<&View>) -> Found {
    let Some(mid) = mid else {
        return vec![(
            "unexpected_disconnect",
            "the client vanished before its first piece".to_string(),
        )];
    };
    [
        (mid.active.len() != 1 || !is_spawn(&mid.active[0].1)).then(|| {
            (
                "spawn",
                format!(
                    "expected a first piece at the spawn position, found {}",
                    actives_text(&mid.active)
                ),
            )
        }),
        (mid.obstacles != pre.obstacles).then(|| {
            (
                "fixed_obstacles",
                "obstacles changed before the first piece".to_string(),
            )
        }),
        (mid.states.first().map(|state| &state.timer)
            != pre.states.first().map(|state| &state.timer))
        .then(|| {
            (
                "gravity_timer",
                "the gravity timer ran without a piece".to_string(),
            )
        }),
    ]
    .into_iter()
    .flatten()
    .collect()
}

/// Gravity, then lockdown, as `gravity` and `deactivate_if_stuck` do
fn fixed_step(
    pre: &View,
    entity: Entity,
    piece: Tetromino,
    mid: Option<&View>,
    dt: Duration,
) -> (Found, FixedEvent) {
    let state = &pre.states[0];
    let rows = rows_of(pre.obstacles.iter().map(|block| &block.cell));
    let mut ticked = state.timer.clone();
    ticked.tick(dt);
    let down = shifted(piece, 0, -1);
    let fell = if ticked.just_finished() && fits(&down, &rows) {
        down
    } else {
        piece
    };
    let stuck = !fits(&shifted(fell, 0, -1), &rows);
    let lockdown = stuck.then(|| match pre.lockdowns[0].clone() {
        Some(mut timer) => {
            timer.tick(dt);
            timer
        }
        None => Timer::new(LOCKDOWN_DURATION, TimerMode::Once),
    });
    if lockdown.as_ref().is_some_and(Timer::just_finished) {
        lock_step(pre, entity, fell, &ticked, mid)
    } else {
        (
            fall_step(pre, entity, fell, &ticked, &lockdown, mid),
            FixedEvent::default(),
        )
    }
}

fn fall_step(
    pre: &View,
    entity: Entity,
    fell: Tetromino,
    ticked: &Timer,
    lockdown: &Option<Timer>,
    mid: Option<&View>,
) -> Found {
    let Some(mid) = mid else {
        return vec![(
            "unexpected_disconnect",
            "the client vanished in a fixed update that locked no piece".to_string(),
        )];
    };
    let state = &pre.states[0];
    let expected = (entity, fell);
    let mid_timer = mid.states.first().map(|state| &state.timer);
    [
        (mid.active.first() != Some(&expected)).then(|| {
            (
                "gravity",
                format!(
                    "expected the active piece {entity:?} at {}, found {}",
                    piece_text(&fell),
                    actives_text(&mid.active)
                ),
            )
        }),
        (mid.obstacles != pre.obstacles).then(|| {
            (
                "fixed_obstacles",
                format!(
                    "obstacles changed without a lock: {}",
                    obstacle_diff(&pre.obstacles, &mid.obstacles)
                ),
            )
        }),
        (mid_timer != Some(ticked)).then(|| {
            (
                "gravity_timer",
                format!(
                    "expected {}, found {}",
                    timer_text(ticked),
                    mid_timer.map_or("none".to_string(), timer_text)
                ),
            )
        }),
        (mid.lockdowns.first() != Some(lockdown)).then(|| {
            (
                "lockdown",
                format!(
                    "expected {}, found {}",
                    lockdown_text(lockdown),
                    mid.lockdowns
                        .first()
                        .map_or("none".to_string(), lockdown_text)
                ),
            )
        }),
        (mid.states.first().map(StateView::progress) != Some(state.progress())).then(|| {
            (
                "fixed_score",
                format!(
                    "score changed without a lock: {:?} -> {:?}",
                    state.progress(),
                    mid.states.first().map(StateView::progress)
                ),
            )
        }),
        (mid.next != pre.next).then(|| {
            (
                "next_changed",
                format!(
                    "the next piece changed without a spawn: {} -> {}",
                    pieces_text(&pre.next),
                    pieces_text(&mid.next)
                ),
            )
        }),
        (mid.hold != pre.hold).then(|| {
            (
                "hold_changed",
                format!(
                    "the held piece changed in a fixed update: {} -> {}",
                    pieces_text(&pre.hold),
                    pieces_text(&mid.hold)
                ),
            )
        }),
    ]
    .into_iter()
    .flatten()
    .collect()
}

/// Lock, line clearing, scoring, and spawning, as `deactivate_if_stuck`,
/// `delete_full_lines`, `update_score`, and `spawn_next_tetromino` do
fn lock_step(
    pre: &View,
    entity: Entity,
    fell: Tetromino,
    ticked: &Timer,
    mid: Option<&View>,
) -> (Found, FixedEvent) {
    let state = &pre.states[0];
    let merged = sorted_blocks(
        pre.obstacles
            .iter()
            .copied()
            .chain(fell.cells.iter().map(|&cell| Block {
                cell,
                color: fell.color,
            }))
            .collect(),
    );
    let (kept, lines) = clear_lines(&merged);
    let progress = scored(state, lines);
    let spawn = pre.next.first().and_then(preview_type).map(spawn_of);
    let topout =
        spawn.is_some_and(|piece| !fits(&piece, &rows_of(kept.iter().map(|block| &block.cell))));
    let spawn_text = spawn
        .as_ref()
        .map_or("an unknown piece".to_string(), piece_text);
    let event = FixedEvent {
        locked: true,
        lines,
        topout,
    };
    let found = match mid {
        None if topout => Vec::new(),
        None => vec![(
            "unexpected_disconnect",
            format!(
                "the client vanished after locking {}, which left room for {spawn_text}",
                piece_text(&fell)
            ),
        )],
        Some(_) if topout => vec![(
            "top_out",
            format!("the next piece {spawn_text} overlaps the stack, but the game went on"),
        )],
        Some(mid) => {
            let new_state = mid.states.first();
            [
                (mid.obstacles != kept).then(|| {
                    (
                        "line_clear",
                        format!(
                            "after locking {} and clearing {lines} rows: {}",
                            piece_text(&fell),
                            obstacle_diff(&kept, &mid.obstacles)
                        ),
                    )
                }),
                new_state
                    .filter(|new| new.progress() != progress)
                    .map(|new| {
                        (
                            "score_model",
                            format!(
                                "{lines} rows from {:?}: expected {progress:?}, found {:?}",
                                state.progress(),
                                new.progress()
                            ),
                        )
                    }),
                new_state
                    .filter(|new| new.level == state.level && new.timer != *ticked)
                    .map(|new| {
                        (
                            "gravity_timer",
                            format!(
                                "expected {}, found {}",
                                timer_text(ticked),
                                timer_text(&new.timer)
                            ),
                        )
                    }),
                (mid.lockdowns.first() != Some(&None))
                    .then(|| ("lockdown", "the lockdown timer survived a lock".to_string())),
                (mid.active.len() != 1
                    || mid.active[0].0 == entity
                    || spawn.is_some_and(|piece| mid.active[0].1 != piece))
                .then(|| {
                    (
                        "spawn",
                        format!(
                            "expected a new active piece {spawn_text}, found {}",
                            actives_text(&mid.active)
                        ),
                    )
                }),
                (mid.hold != pre.hold).then(|| {
                    (
                        "hold_changed",
                        format!(
                            "the held piece changed in a fixed update: {} -> {}",
                            pieces_text(&pre.hold),
                            pieces_text(&mid.hold)
                        ),
                    )
                }),
            ]
            .into_iter()
            .flatten()
            .collect()
        }
    };
    (found, event)
}

/// One input observer of the game
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Op {
    /// `handle_user_input`, which writes the active piece directly
    Move,
    /// `swap_hold`, which writes the active and held pieces with commands
    Swap,
    /// `update_hard_drop`, which writes the state directly
    Toggle,
}

const ORDERS: [[Op; 3]; 6] = [
    [Op::Move, Op::Swap, Op::Toggle],
    [Op::Move, Op::Toggle, Op::Swap],
    [Op::Swap, Op::Move, Op::Toggle],
    [Op::Swap, Op::Toggle, Op::Move],
    [Op::Toggle, Op::Move, Op::Swap],
    [Op::Toggle, Op::Swap, Op::Move],
];

const ORDER_NAMES: [&str; 6] = [
    "move,hold,drop",
    "move,drop,hold",
    "hold,move,drop",
    "hold,drop,move",
    "drop,move,hold",
    "drop,hold,move",
];

/// Index in `ORDERS` of the order of the move, hold, and drop observers in a
/// list of observer roles
fn modeled_order(order: &str) -> Option<usize> {
    let modeled = order
        .split(',')
        .filter(|role| matches!(*role, "move" | "hold" | "drop"))
        .collect::<Vec<_>>()
        .join(",");
    ORDER_NAMES.iter().position(|name| *name == modeled)
}

/// Pieces and drop settings that the input observers change
#[derive(Clone, Copy, Debug, PartialEq)]
struct Pieces {
    active: Tetromino,
    hold: Option<Tetromino>,
    next: Option<Tetromino>,
    /// Whether `next` is known, which it is not after the first hold
    next_known: bool,
    hard_drop: bool,
    gravity: u32,
}

impl Pieces {
    fn text(&self) -> String {
        format!(
            "active {} hold {} next {} hard drop {} gravity {}",
            piece_text(&self.active),
            self.hold.as_ref().map_or("none".to_string(), piece_text),
            if self.next_known {
                self.next.as_ref().map_or("none".to_string(), piece_text)
            } else {
                "any".to_string()
            },
            self.hard_drop,
            self.gravity
        )
    }
}

/// Down by the manual drop gravity, left, right, then rotate, each skipped
/// when it does not fit, as `handle_user_input` does
fn moved(piece: Tetromino, keys: u8, gravity: u32, rows: &Rows) -> Tetromino {
    let drops = if keys & DOWN != 0 {
        gravity as usize
    } else {
        0
    };
    let shifted_piece = repeat_n((0, -1), drops)
        .chain((keys & LEFT != 0).then_some((-1, 0)))
        .chain((keys & RIGHT != 0).then_some((1, 0)))
        .fold(piece, |current, (dx, dy)| {
            Some(shifted(current, dx, dy))
                .filter(|next| fits(next, rows))
                .unwrap_or(current)
        });
    Some(rotated(shifted_piece))
        .filter(|turned| keys & ROTATE != 0 && fits(turned, rows))
        .unwrap_or(shifted_piece)
}

/// The swap that `swap_hold` would make, if any
fn swapped(now: &Pieces, rows: &Rows) -> Option<Pieces> {
    let incoming = now.hold.or(now.next)?;
    let Cell(out_x, out_y) = center_cell(&now.active);
    let Cell(in_x, in_y) = center_cell(&incoming);
    let placed = shifted(incoming, out_x - in_x, out_y - in_y);
    (0..=MAX_KICKS)
        .map(|kick| shifted(placed, 0, kick))
        .find(|kicked| fits(kicked, rows))
        .map(|active| Pieces {
            active,
            hold: Some(shifted(now.active, SIDE - out_x, SIDE - out_y)),
            next: if now.hold.is_some() { now.next } else { None },
            next_known: now.hold.is_some() && now.next_known,
            ..*now
        })
}

fn toggled(now: Pieces) -> Pieces {
    Pieces {
        hard_drop: !now.hard_drop,
        gravity: if now.hard_drop {
            SOFT_DROP_GRAVITY
        } else {
            HARD_DROP_GRAVITY
        },
        ..now
    }
}

/// Run the observers in the given order.  Direct writes take effect at once,
/// while the swap's commands apply after every observer has run.
fn simulate(start: Pieces, keys: u8, rows: &Rows, order: &[Op; 3]) -> Pieces {
    let (direct, deferred) =
        order
            .iter()
            .fold((start, None::<Pieces>), |(now, later), op| match op {
                Op::Move => (
                    Pieces {
                        active: moved(now.active, keys, now.gravity, rows),
                        ..now
                    },
                    later,
                ),
                Op::Swap if keys & HOLD != 0 => (now, swapped(&now, rows).or(later)),
                Op::Toggle if keys & HARD_DROP != 0 => (toggled(now), later),
                _ => (now, later),
            });
    deferred.map_or(direct, |swap| Pieces {
        active: swap.active,
        hold: swap.hold,
        next: swap.next,
        next_known: swap.next_known,
        ..direct
    })
}

fn matches_outcome(outcome: &Pieces, post: &View) -> bool {
    let next_ok = if outcome.next_known {
        post.next.first().copied() == outcome.next
    } else {
        post.next.len() == 1 && preview_type(&post.next[0]).is_some()
    };
    post.active.len() == 1
        && post.active[0].1 == outcome.active
        && post.hold.first().copied() == outcome.hold
        && next_ok
        && post.states.first().is_some_and(|state| {
            state.hard_drop == outcome.hard_drop && state.gravity == outcome.gravity
        })
}

/// What the input handling did to a client
#[derive(Clone, Copy, Debug, Default)]
struct UpdateEvent {
    swapped: bool,
    /// Whether the observer order changes the outcome of these inputs
    ambiguous: bool,
    /// Observer orders, as in `ORDERS`, that explain the outcome
    hits: [bool; 6],
    /// Whether several messages arrived in one tick, which is not modeled
    multi: bool,
}

/// Check the outcome of one input message against every order of the input
/// observers, and against the order in which they actually run, if known
fn input_model(mid: &View, post: &View, keys: u8, order: Option<usize>) -> (Found, UpdateEvent) {
    let modelable = mid.active.len() == 1
        && mid.states.len() == 1
        && mid.next.len() <= 1
        && mid.hold.len() <= 1
        && actives_on_board(&mid.active)
        && obstacles_sane(&mid.obstacles);
    if !modelable {
        return (Vec::new(), UpdateEvent::default());
    }
    let (entity, active) = mid.active[0];
    let state = &mid.states[0];
    let rows = rows_of(mid.obstacles.iter().map(|block| &block.cell));
    let start = Pieces {
        active,
        hold: mid.hold.first().copied(),
        next: mid.next.first().copied(),
        next_known: true,
        hard_drop: state.hard_drop,
        gravity: state.gravity,
    };
    let outcomes: Vec<Pieces> = ORDERS
        .iter()
        .map(|order| simulate(start, keys, &rows, order))
        .collect();
    let hits: [bool; 6] = std::array::from_fn(|index| matches_outcome(&outcomes[index], post));
    let ambiguous = outcomes.iter().any(|outcome| *outcome != outcomes[0]);
    let swapped = post.hold != mid.hold;
    let outgoing = if keys & ROTATE != 0 {
        vec![active, rotated(active)]
    } else {
        vec![active]
    };
    let shape_ok = !swapped
        || post.hold.first().is_some_and(|held| {
            outgoing
                .iter()
                .any(|out| shape(out) == shape(held) && out.color == held.color)
        });
    let same_entity = post
        .active
        .first()
        .is_none_or(|(moved, _)| *moved == entity);
    let found = [
        (!shape_ok).then(|| {
            (
                "hold_shape",
                format!(
                    "holding {} with {} put {} in the hold window",
                    piece_text(&active),
                    key_names(keys),
                    pieces_text(&post.hold)
                ),
            )
        }),
        (!same_entity).then(|| {
            (
                "input_model",
                format!(
                    "the active piece moved from entity {entity:?} to {}",
                    actives_text(&post.active)
                ),
            )
        }),
        order
            .filter(|&index| !hits[index] && hits.contains(&true))
            .map(|index| {
                (
                    "input_order",
                    format!(
                        "{} from {}: the observers run as {}, which gives {}, but the outcome is that of another order",
                        key_names(keys),
                        Pieces::text(&start),
                        ORDER_NAMES[index],
                        Pieces::text(&outcomes[index])
                    ),
                )
            }),
        (!hits.contains(&true)).then(|| {
            let expected: BTreeSet<String> = outcomes.iter().map(Pieces::text).collect();
            (
                "input_model",
                format!(
                    "{} from {} on {}: expected one of [{}], found active {} hold {} next {} {}",
                    key_names(keys),
                    Pieces::text(&start),
                    View::summary(mid),
                    expected.into_iter().collect::<Vec<_>>().join(" | "),
                    actives_text(&post.active),
                    pieces_text(&post.hold),
                    pieces_text(&post.next),
                    post.states
                        .first()
                        .map_or("no state".to_string(), StateView::text)
                ),
            )
        }),
    ];
    (
        found.into_iter().flatten().collect(),
        UpdateEvent {
            swapped,
            ambiguous,
            hits,
            multi: false,
        },
    )
}

fn unchanged_pieces(mid: &View, post: &View) -> Found {
    let toggles = |view: &View| {
        view.states
            .first()
            .map(|state| (state.hard_drop, state.gravity))
    };
    let same = mid.active == post.active
        && mid.next == post.next
        && mid.hold == post.hold
        && toggles(mid) == toggles(post);
    (!same)
        .then(|| {
            (
                "isolation",
                format!(
                    "pieces changed without input: active {} -> {}, next {} -> {}, hold {} -> {}, hard drop {:?} -> {:?}",
                    actives_text(&mid.active),
                    actives_text(&post.active),
                    pieces_text(&mid.next),
                    pieces_text(&post.next),
                    pieces_text(&mid.hold),
                    pieces_text(&post.hold),
                    toggles(mid),
                    toggles(post)
                ),
            )
        })
        .into_iter()
        .collect()
}

/// Check the input handling of a tick, given the inputs that reached the game
fn check_update(
    mid: &View,
    post: &View,
    keys: &[u8],
    order: Option<usize>,
) -> (Found, UpdateEvent) {
    let inputs = keys
        .iter()
        .map(|&keys| key_names(keys))
        .collect::<Vec<_>>()
        .join(", ");
    let board_kind = if keys.is_empty() {
        "isolation"
    } else {
        "input_board"
    };
    let progress = |view: &View| view.states.first().map(StateView::progress);
    let timers = |view: &View| {
        (
            view.states.first().map(|state| state.timer.clone()),
            view.lockdowns.clone(),
        )
    };
    let board = [
        (post.obstacles != mid.obstacles).then(|| {
            (
                board_kind,
                format!(
                    "obstacles changed while handling inputs [{inputs}]: {}",
                    obstacle_diff(&mid.obstacles, &post.obstacles)
                ),
            )
        }),
        (progress(post) != progress(mid)).then(|| {
            (
                board_kind,
                format!(
                    "score changed while handling inputs [{inputs}]: {:?} -> {:?}",
                    progress(mid),
                    progress(post)
                ),
            )
        }),
        (timers(post) != timers(mid)).then(|| {
            (
                "update_timers",
                format!("timers changed while handling inputs [{inputs}]"),
            )
        }),
    ];
    let (pieces, event) = match keys {
        [] => (unchanged_pieces(mid, post), UpdateEvent::default()),
        [only] if only & END_GAME != 0 => (Vec::new(), UpdateEvent::default()),
        [only] => input_model(mid, post, *only, order),
        _ => (
            Vec::new(),
            UpdateEvent {
                multi: true,
                ..default()
            },
        ),
    };
    (board.into_iter().flatten().chain(pieces).collect(), event)
}

/// Checks of the score across a whole tick
fn score_findings(pre: &View, post: &View) -> Found {
    let (Some(before), Some(after)) = (pre.states.first(), post.states.first()) else {
        return Vec::new();
    };
    let gain = after.score.checked_sub(before.score);
    let lines = after.lines.checked_sub(before.lines);
    let unit = before.level + 1;
    [
        gain.is_none().then(|| {
            (
                "score_decreased",
                format!("{} -> {}", before.score, after.score),
            )
        }),
        lines.is_none().then(|| {
            (
                "lines_decreased",
                format!("{} -> {}", before.lines, after.lines),
            )
        }),
        gain.filter(|&gain| gain != 0 && !MULTIPLIERS[1..].iter().any(|m| m * unit == gain))
            .map(|gain| {
                (
                    "score_delta",
                    format!("gained {gain} points at level {}", before.level),
                )
            }),
        gain.zip(lines)
            .filter(|&(gain, lines)| {
                MULTIPLIERS
                    .get(lines as usize)
                    .is_none_or(|m| m * unit != gain)
            })
            .map(|(gain, lines)| {
                (
                    "lines_vs_score",
                    format!(
                        "{lines} rows cleared for {gain} points at level {}",
                        before.level
                    ),
                )
            }),
        (after.level < before.level || after.level > before.level + 1).then(|| {
            (
                "level_step",
                format!("level {} -> {}", before.level, after.level),
            )
        }),
    ]
    .into_iter()
    .flatten()
    .collect()
}

// ---------------------------------------------------------------------------
// Runs

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Act {
    Connect,
    Send(u8),
    /// Stop updating the client, so that it stops sending heartbeats
    Freeze,
    /// Despawn the client's link on the server
    Kill,
    /// Disconnect the client's link gracefully on the server
    Leave,
}

impl Act {
    fn text(self) -> String {
        match self {
            Act::Connect => "connect".to_string(),
            Act::Send(keys) => format!("send {}", key_names(keys)),
            Act::Freeze => "freeze".to_string(),
            Act::Kill => "kill".to_string(),
            Act::Leave => "leave".to_string(),
        }
    }

    fn parse(words: &[&str]) -> Option<Act> {
        match words {
            ["connect"] => Some(Act::Connect),
            ["send", keys] => parse_keys(keys).map(Act::Send),
            ["freeze"] => Some(Act::Freeze),
            ["kill"] => Some(Act::Kill),
            ["leave"] => Some(Act::Leave),
            _ => None,
        }
    }
}

/// An action that the harness took before a tick
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Step {
    tick: u32,
    slot: usize,
    act: Act,
}

struct Script {
    seed: u64,
    slots: usize,
    steps: Vec<Step>,
}

impl Script {
    fn render(&self) -> String {
        once(format!("seed {} slots {}", self.seed, self.slots))
            .chain(
                self.steps
                    .iter()
                    .map(|step| format!("{} {} {}", step.tick, step.slot, step.act.text())),
            )
            .collect::<Vec<_>>()
            .join("\n")
    }

    fn parse(text: &str) -> Option<Script> {
        let mut lines = text
            .lines()
            .map(str::trim)
            .filter(|line| !line.is_empty() && !line.starts_with('#') && !line.starts_with("---"));
        let header: Vec<&str> = lines.next()?.split_whitespace().collect();
        let (seed, slots): (u64, usize) = match header.as_slice() {
            ["seed", seed, "slots", slots] => (seed.parse().ok()?, slots.parse().ok()?),
            _ => return None,
        };
        let steps = lines
            .map(|line| {
                let words: Vec<&str> = line.split_whitespace().collect();
                match words.as_slice() {
                    [tick, slot, rest @ ..] => Some(Step {
                        tick: tick.parse().ok()?,
                        slot: slot.parse().ok()?,
                        act: Act::parse(rest)?,
                    }),
                    _ => None,
                }
            })
            .collect::<Option<Vec<_>>>()?;
        Some(Script { seed, slots, steps })
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Exit {
    EndGame,
    Leave,
}

struct Session {
    client: App,
    link: Entity,
    since: u32,
    fixed_seen: u32,
    frozen: Option<u32>,
    leaving: Option<(Exit, u32)>,
    policy: Policy,
    next_action: u32,
    plan: Option<Plan>,
    /// Ticks at which the messages that the server has not handled yet were
    /// sent, so that a bot waits for the outcome of its last input
    in_flight: VecDeque<u32>,
}

enum Slot {
    /// Free until the given tick
    Idle(u32),
    Live(Box<Session>),
}

/// A session as the checks of one tick see it
struct Seat {
    slot: usize,
    link: Entity,
    since: u32,
    fixed_seen: u32,
    frozen: Option<u32>,
    leaving: Option<(Exit, u32)>,
    alive: bool,
}

impl Seat {
    fn of(slot: usize, session: &Session, alive: bool) -> Seat {
        Seat {
            slot,
            link: session.link,
            since: session.since,
            fixed_seen: session.fixed_seen,
            frozen: session.frozen,
            leaving: session.leaving,
            alive,
        }
    }

    fn finding(&self, kind: &'static str, detail: String) -> Finding {
        Finding {
            kind,
            slot: Some(self.slot),
            link: Some(self.link),
            detail,
        }
    }
}

#[derive(Clone, Debug)]
struct Finding {
    kind: &'static str,
    slot: Option<usize>,
    link: Option<Entity>,
    detail: String,
}

#[derive(Clone, Debug)]
struct Violation {
    tick: u32,
    finding: Finding,
    boards: Option<String>,
}

#[derive(Clone, Debug)]
enum Target {
    Kind(&'static str),
    /// First line of a panic message, which holds its location
    Panic(String),
}

impl Target {
    fn key(&self) -> String {
        match self {
            Target::Kind(kind) => format!("kind {kind}"),
            Target::Panic(head) => format!("panic {head}"),
        }
    }
}

#[derive(Clone, Debug, Default)]
struct Stats {
    ticks: u64,
    games: u64,
    max_clients: usize,
    topouts: u64,
    end_games: u64,
    leaves: u64,
    kills: u64,
    freezes: u64,
    timeouts: u64,
    sent: u64,
    received: u64,
    locks: u64,
    clears: [u64; 5],
    level_ups: u64,
    max_level: u32,
    max_score: u32,
    /// Ticks between sending a message and the server handling it
    latency_ticks: u64,
    max_latency: u32,
    /// Messages with both Hold and EndGame that the server handled
    hold_end_games: u64,
    swaps: u64,
    ambiguous: u64,
    order_hits: [u64; 6],
    unmodeled_fixed: u64,
    unmodeled_inputs: u64,
}

impl Stats {
    fn merged(&self, other: &Stats) -> Stats {
        Stats {
            ticks: self.ticks + other.ticks,
            games: self.games + other.games,
            max_clients: self.max_clients.max(other.max_clients),
            topouts: self.topouts + other.topouts,
            end_games: self.end_games + other.end_games,
            leaves: self.leaves + other.leaves,
            kills: self.kills + other.kills,
            freezes: self.freezes + other.freezes,
            timeouts: self.timeouts + other.timeouts,
            sent: self.sent + other.sent,
            received: self.received + other.received,
            locks: self.locks + other.locks,
            clears: std::array::from_fn(|index| self.clears[index] + other.clears[index]),
            level_ups: self.level_ups + other.level_ups,
            max_level: self.max_level.max(other.max_level),
            max_score: self.max_score.max(other.max_score),
            swaps: self.swaps + other.swaps,
            ambiguous: self.ambiguous + other.ambiguous,
            order_hits: std::array::from_fn(|index| {
                self.order_hits[index] + other.order_hits[index]
            }),
            unmodeled_fixed: self.unmodeled_fixed + other.unmodeled_fixed,
            unmodeled_inputs: self.unmodeled_inputs + other.unmodeled_inputs,
            latency_ticks: self.latency_ticks + other.latency_ticks,
            max_latency: self.max_latency.max(other.max_latency),
            hold_end_games: self.hold_end_games + other.hold_end_games,
        }
    }

    /// Observer orders that explain every input whose outcome depends on the
    /// order
    fn orders(&self) -> String {
        let consistent: Vec<&str> = ORDER_NAMES
            .iter()
            .zip(self.order_hits)
            .filter(|&(_, hits)| hits == self.ambiguous)
            .map(|(&name, _)| name)
            .collect();
        format!("[{}]", consistent.join(" "))
    }
}

impl fmt::Display for Stats {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            f,
            "ticks={} games={} max_clients={} topouts={} end_games={} leaves={} kills={} freezes={} timeouts={} sent={} received={} locks={} clears(1-4)={:?} level_ups={} max_level={} max_score={} swaps={} hold_end_games={} order_dependent_inputs={} unmodeled_fixed={} unmodeled_inputs={} latency_ticks(sum,max)=({},{})",
            self.ticks,
            self.games,
            self.max_clients,
            self.topouts,
            self.end_games,
            self.leaves,
            self.kills,
            self.freezes,
            self.timeouts,
            self.sent,
            self.received,
            self.locks,
            &self.clears[1..],
            self.level_ups,
            self.max_level,
            self.max_score,
            self.swaps,
            self.hold_end_games,
            self.ambiguous,
            self.unmodeled_fixed,
            self.unmodeled_inputs,
            self.latency_ticks,
            self.max_latency
        )
    }
}

/// One seed: a server, its slots, and the checks between ticks
struct Run {
    server: App,
    server_entity: Entity,
    dt: Duration,
    order: String,
    /// Index in `ORDERS` of the order in which the input observers run
    order_index: Option<usize>,
    slots: Vec<Slot>,
    rng: Rng,
    /// Actions by tick when replaying a trace
    script: Option<BTreeMap<u32, Vec<(usize, Act)>>>,
    target: Option<Target>,
    trace: Vec<Step>,
    tick: u32,
    next_port: u16,
    pre: Snapshot,
    stale_owners: BTreeMap<Entity, u32>,
    unowned: BTreeMap<Entity, u32>,
    stats: Stats,
    counts: BTreeMap<&'static str, u64>,
    violations: Vec<Violation>,
}

impl Run {
    fn new(seed: u64, slots: usize, script: Option<&[Step]>, target: Option<Target>) -> Run {
        let mut rng = Rng::new(seed);
        let mut server = fuzz_server(
            GameConfig {
                bag: BagType::FixedSeed(seed),
                ..default()
            },
            (seed % SHIFTS) as usize,
        );
        // Run the startup systems, which spawn the server entity
        server.update();
        let world = server.world_mut();
        let server_entity = world
            .query_filtered::<Entity, With<RawServer>>()
            .single(world)
            .expect("the server entity exists after startup");
        let dt = world.resource::<Time<Fixed>>().timestep();
        let order = input_observer_order(world);
        let order_index = modeled_order(&order);
        world.resource_mut::<FixedRuns>().0 = 0;
        world.resource_mut::<Mid>().0 = None;
        world.resource_mut::<Received>().0.clear();
        let script = script.map(|steps| {
            steps.iter().fold(
                BTreeMap::new(),
                |mut by_tick: BTreeMap<u32, Vec<(usize, Act)>>, step| {
                    by_tick
                        .entry(step.tick)
                        .or_default()
                        .push((step.slot, step.act));
                    by_tick
                },
            )
        });
        let replaying = script.is_some();
        let slots = (0..slots)
            .map(|_| {
                Slot::Idle(if replaying {
                    u32::MAX
                } else if rng.chance(0.5) {
                    0
                } else {
                    rng.below(300) as u32
                })
            })
            .collect();
        Run {
            server,
            server_entity,
            dt,
            order,
            order_index,
            slots,
            rng,
            script,
            target,
            trace: Vec::new(),
            tick: 0,
            next_port: 1024,
            pre: Snapshot::default(),
            stale_owners: BTreeMap::new(),
            unowned: BTreeMap::new(),
            stats: Stats::default(),
            counts: BTreeMap::new(),
            violations: Vec::new(),
        }
    }

    fn done(&self) -> bool {
        match &self.target {
            Some(Target::Kind(kind)) => self.counts.contains_key(*kind),
            _ => false,
        }
    }

    fn reconnect_at(&mut self) -> u32 {
        if self.script.is_some() {
            u32::MAX
        } else {
            self.tick + 1 + self.rng.below(RECONNECT_TICKS) as u32
        }
    }

    fn decide(&mut self) -> Vec<(usize, Act)> {
        if let Some(script) = &self.script {
            return script.get(&self.tick).cloned().unwrap_or_default();
        }
        let tick = self.tick;
        let Run {
            slots, rng, pre, ..
        } = self;
        slots
            .iter_mut()
            .enumerate()
            .filter_map(|(index, slot)| choose(slot, tick, rng, pre).map(|act| (index, act)))
            .collect()
    }

    fn apply(&mut self, slot: usize, act: Act) {
        let applied = match act {
            Act::Connect => self.connect(slot),
            Act::Send(keys) => self.send(slot, keys),
            Act::Freeze => self.freeze(slot),
            Act::Kill => self.kill(slot),
            Act::Leave => self.leave(slot),
        };
        if applied {
            self.trace.push(Step {
                tick: self.tick,
                slot,
                act,
            });
        }
    }

    fn connect(&mut self, slot: usize) -> bool {
        if !matches!(self.slots.get(slot), Some(Slot::Idle(_))) {
            return false;
        }
        let (client_io, server_io) = CrossbeamIo::new_pair();
        let link = open_link(
            self.server.world_mut(),
            self.server_entity,
            server_io,
            self.next_port,
        );
        self.next_port = self.next_port.checked_add(1).unwrap_or(1024);
        let session = Session {
            client: fuzz_client(client_io),
            link,
            since: self.tick,
            fixed_seen: 0,
            frozen: None,
            leaving: None,
            policy: Policy::pick(&mut self.rng, slot),
            next_action: self.tick + 1,
            plan: None,
            in_flight: VecDeque::new(),
        };
        self.slots[slot] = Slot::Live(Box::new(session));
        self.stats.games += 1;
        true
    }

    fn send(&mut self, slot: usize, keys: u8) -> bool {
        let tick = self.tick;
        match self.slots.get_mut(slot) {
            Some(Slot::Live(session)) if session.frozen.is_none() && session.leaving.is_none() => {
                let sent = send_keys(&mut session.client, keys);
                if sent && keys & END_GAME != 0 {
                    session.leaving = Some((Exit::EndGame, tick));
                }
                if sent {
                    session.in_flight.push_back(tick);
                }
                self.stats.sent += sent as u64;
                sent
            }
            _ => false,
        }
    }

    fn freeze(&mut self, slot: usize) -> bool {
        let tick = self.tick;
        match self.slots.get_mut(slot) {
            Some(Slot::Live(session)) if session.frozen.is_none() && session.leaving.is_none() => {
                session.frozen = Some(tick);
                self.stats.freezes += 1;
                true
            }
            _ => false,
        }
    }

    fn kill(&mut self, slot: usize) -> bool {
        let link = match self.slots.get(slot) {
            Some(Slot::Live(session)) if session.frozen.is_none() && session.leaving.is_none() => {
                session.link
            }
            _ => return false,
        };
        let world = self.server.world_mut();
        world.despawn(link);
        world.flush();
        let idle = Slot::Idle(self.reconnect_at());
        // Dropping the session drops its client, whose link is gone
        self.slots[slot] = idle;
        self.stats.kills += 1;
        true
    }

    fn leave(&mut self, slot: usize) -> bool {
        let tick = self.tick;
        let link = match self.slots.get_mut(slot) {
            Some(Slot::Live(session)) if session.frozen.is_none() && session.leaving.is_none() => {
                session.leaving = Some((Exit::Leave, tick));
                session.link
            }
            _ => return false,
        };
        let world = self.server.world_mut();
        world.entity_mut(link).insert(Disconnecting);
        world.flush();
        true
    }

    /// Take out the sessions whose link the server despawned in this tick
    fn reap(&mut self) -> Vec<(usize, Box<Session>)> {
        let gone: Vec<usize> = {
            let world = self.server.world();
            self.slots
                .iter()
                .enumerate()
                .filter_map(|(index, slot)| match slot {
                    Slot::Live(session) if world.get_entity(session.link).is_err() => Some(index),
                    _ => None,
                })
                .collect()
        };
        gone.into_iter()
            .filter_map(|index| {
                let idle = Slot::Idle(self.reconnect_at());
                match std::mem::replace(&mut self.slots[index], idle) {
                    Slot::Live(session) => Some((index, session)),
                    Slot::Idle(_) => None,
                }
            })
            .collect()
    }

    fn step(&mut self) {
        let actions = self.decide();
        for (slot, act) in actions {
            self.apply(slot, act);
        }
        self.slots.iter_mut().for_each(|slot| match slot {
            Slot::Live(session) if session.frozen.is_none() => session.client.update(),
            _ => {}
        });
        self.server.update();

        let world = self.server.world_mut();
        let fixed_runs = std::mem::take(&mut world.resource_mut::<FixedRuns>().0);
        let mid = world.resource_mut::<Mid>().0.take();
        let received = std::mem::take(&mut world.resource_mut::<Received>().0);
        let post = world
            .run_system_cached(take_snapshot)
            .expect("the snapshot system runs on the server world");

        let tick = self.tick;
        let stats = &mut self.stats;
        self.slots.iter_mut().for_each(|slot| {
            if let Slot::Live(session) = slot {
                session.fixed_seen += fixed_runs;
                let handled = received
                    .iter()
                    .filter(|&&(link, _)| link == session.link)
                    .count();
                (0..handled)
                    .filter_map(|_| session.in_flight.pop_front())
                    .for_each(|sent| {
                        stats.latency_ticks += u64::from(tick - sent);
                        stats.max_latency = stats.max_latency.max(tick - sent);
                    });
            }
        });
        let ended = self.reap();
        let seats: Vec<Seat> = self
            .slots
            .iter()
            .enumerate()
            .filter_map(|(index, slot)| match slot {
                Slot::Live(session) => Some(Seat::of(index, session, true)),
                Slot::Idle(_) => None,
            })
            .chain(
                ended
                    .iter()
                    .map(|(index, session)| Seat::of(*index, session, false)),
            )
            .collect();
        let findings = self.check(&seats, fixed_runs, mid.as_ref(), &received, &post);
        self.record(findings, mid.as_ref(), &post);

        drop(ended);
        self.pre = post;
        self.stats.ticks += 1;
        self.tick += 1;
    }

    /// Findings about entities whose owner is gone, after a grace period
    fn ownership(&mut self, post: &Snapshot) -> Vec<Finding> {
        let tick = self.tick;
        let stale: BTreeSet<Entity> = post
            .views
            .keys()
            .filter(|owner| !post.links.contains(owner))
            .copied()
            .collect();
        self.stale_owners.retain(|owner, _| stale.contains(owner));
        stale.iter().for_each(|&owner| {
            self.stale_owners.entry(owner).or_insert(tick);
        });
        self.unowned
            .retain(|entity, _| post.unowned.contains(entity));
        post.unowned.iter().for_each(|&entity| {
            self.unowned.entry(entity).or_insert(tick);
        });
        let owners = self
            .stale_owners
            .iter()
            .filter(|&(_, &since)| tick - since == GRACE_TICKS)
            .map(|(&owner, &since)| Finding {
                kind: "orphan_owner",
                slot: None,
                link: Some(owner),
                detail: format!(
                    "entities owned by {owner:?}, which is not a connected client, since tick {since}: {}",
                    post.views[&owner].summary()
                ),
            });
        let loose = self
            .unowned
            .iter()
            .filter(|&(_, &since)| tick - since == GRACE_TICKS)
            .map(|(&entity, &since)| Finding {
                kind: "orphan_entity",
                slot: None,
                link: None,
                detail: format!("game entity {entity:?} has had no owner since tick {since}"),
            });
        owners.chain(loose).collect()
    }

    fn check(
        &mut self,
        seats: &[Seat],
        fixed_runs: u32,
        mid: Option<&Snapshot>,
        received: &[(Entity, u8)],
        post: &Snapshot,
    ) -> Vec<Finding> {
        let tick = self.tick;
        self.stats.received += received.len() as u64;
        self.stats.hold_end_games += received
            .iter()
            .filter(|&&(_, keys)| keys & (HOLD | END_GAME) == HOLD | END_GAME)
            .count() as u64;
        self.stats.max_clients = self
            .stats
            .max_clients
            .max(seats.iter().filter(|seat| seat.alive).count());
        let mut findings = self.ownership(post);
        for seat in seats {
            let at = |found: Found| {
                found
                    .into_iter()
                    .map(|(kind, detail)| seat.finding(kind, detail))
                    .collect::<Vec<_>>()
            };
            let pre = if seat.since < tick {
                self.pre.views.get(&seat.link)
            } else {
                None
            };
            let mid_view = mid.and_then(|snapshot| snapshot.views.get(&seat.link));
            let post_view = if seat.alive {
                post.views.get(&seat.link)
            } else {
                None
            };
            let keys: Vec<u8> = received
                .iter()
                .filter(|&&(link, _)| link == seat.link)
                .map(|&(_, keys)| keys)
                .collect();

            if seat.alive {
                let empty = View::default();
                findings.extend(at(static_findings(
                    post_view.unwrap_or(&empty),
                    seat.fixed_seen > 0,
                )));
                if let Some(state) = post_view.and_then(|view| view.states.first()) {
                    self.stats.max_level = self.stats.max_level.max(state.level);
                    self.stats.max_score = self.stats.max_score.max(state.score);
                }
            }

            // A frozen client may time out before the snapshot before the
            // inputs, since nothing orders the two systems
            let timed_out_early = mid_view.is_none() && seat.frozen.is_some();
            let fixed = match pre {
                Some(pre) if fixed_runs == 1 && !timed_out_early => {
                    let checked = check_fixed(pre, mid_view, self.dt);
                    if checked.is_none() {
                        self.stats.unmodeled_fixed += 1;
                    }
                    checked.map(|(found, event)| {
                        findings.extend(at(found));
                        event
                    })
                }
                Some(_) => {
                    self.stats.unmodeled_fixed += 1;
                    None
                }
                None => None,
            };
            if let Some(event) = fixed {
                self.stats.locks += event.locked as u64;
                if event.lines > 0 {
                    self.stats.clears[(event.lines as usize).min(4)] += 1;
                }
            }

            if let (Some(mid_view), Some(post_view)) = (mid_view, post_view) {
                let (found, event) = check_update(mid_view, post_view, &keys, self.order_index);
                findings.extend(at(found));
                self.stats.swaps += event.swapped as u64;
                self.stats.unmodeled_inputs += event.multi as u64;
                if event.ambiguous {
                    self.stats.ambiguous += 1;
                    self.stats
                        .order_hits
                        .iter_mut()
                        .zip(event.hits)
                        .for_each(|(count, hit)| *count += hit as u64);
                }
            }

            if let (Some(pre), Some(post_view)) = (pre, post_view) {
                findings.extend(at(score_findings(pre, post_view)));
                let level_up = pre
                    .states
                    .first()
                    .zip(post_view.states.first())
                    .is_some_and(|(before, after)| after.level > before.level);
                self.stats.level_ups += level_up as u64;
            }

            if seat.alive {
                let overdue = match seat.leaving {
                    Some((Exit::EndGame, sent)) if tick == sent + LEAVE_TICKS + 1 => Some((
                        "end_game_ignored",
                        format!("the game still runs {} ticks after EndGame", tick - sent),
                    )),
                    Some((Exit::Leave, left)) if tick == left + LEAVE_TICKS + 1 => Some((
                        "leave_ignored",
                        format!(
                            "the link still exists {} ticks after a graceful disconnect",
                            tick - left
                        ),
                    )),
                    _ => None,
                }
                .or_else(|| {
                    seat.frozen
                        .filter(|&froze| tick == froze + FREEZE_TICKS + 1)
                        .map(|froze| {
                            (
                                "frozen_not_disconnected",
                                format!(
                                    "a client that froze {} ticks ago is still connected",
                                    tick - froze
                                ),
                            )
                        })
                });
                findings.extend(overdue.map(|(kind, detail)| seat.finding(kind, detail)));
            } else {
                let vanished_in_fixed = mid_view.is_none();
                let topout = fixed.is_some_and(|event| event.topout)
                    || (fixed.is_none() && vanished_in_fixed);
                match seat.leaving {
                    Some((Exit::EndGame, _)) => self.stats.end_games += 1,
                    Some((Exit::Leave, _)) => self.stats.leaves += 1,
                    None if topout => self.stats.topouts += 1,
                    None if seat.frozen.is_some() => self.stats.timeouts += 1,
                    // The fixed update check already reported a client that
                    // vanished there
                    None if fixed.is_some() && vanished_in_fixed => {}
                    None => findings.push(seat.finding(
                        "unexpected_disconnect",
                        "the server dropped a client that sent no EndGame, did not leave, and did not freeze"
                            .to_string(),
                    )),
                }
            }
        }
        findings
    }

    fn record(&mut self, findings: Vec<Finding>, mid: Option<&Snapshot>, post: &Snapshot) {
        for finding in findings {
            *self.counts.entry(finding.kind).or_default() += 1;
            if self.violations.len() >= MAX_REPORTS {
                continue;
            }
            let wanted = matches!(&self.target, Some(Target::Kind(kind)) if *kind == finding.kind);
            let boards = (self.violations.len() < MAX_BOARDS || wanted)
                .then(|| self.boards(&finding, mid, post));
            self.violations.push(Violation {
                tick: self.tick,
                finding,
                boards,
            });
        }
    }

    fn boards(&self, finding: &Finding, mid: Option<&Snapshot>, post: &Snapshot) -> String {
        let Some(link) = finding.link else {
            return String::new();
        };
        [
            ("after the previous tick", Some(&self.pre)),
            ("after the fixed update", mid),
            ("after this tick", Some(post)),
        ]
        .into_iter()
        .map(
            |(label, snapshot)| match snapshot.and_then(|snapshot| snapshot.views.get(&link)) {
                Some(view) => format!("  {label}:\n{}", view.dump()),
                None => format!("  {label}: no entities"),
            },
        )
        .collect::<Vec<_>>()
        .join("\n")
    }
}

/// Pick the next action of a slot, if any
fn choose(slot: &mut Slot, tick: u32, rng: &mut Rng, pre: &Snapshot) -> Option<Act> {
    match slot {
        Slot::Idle(at) => (tick >= *at).then_some(Act::Connect),
        Slot::Live(session) if session.frozen.is_some() || session.leaving.is_some() => None,
        Slot::Live(session) => {
            let steady = session.policy.steady();
            if !steady && rng.chance(P_KILL) {
                return Some(Act::Kill);
            }
            if !steady && rng.chance(P_LEAVE) {
                return Some(Act::Leave);
            }
            if !steady && tick - session.since >= FREEZE_AFTER && rng.chance(P_FREEZE) {
                return Some(Act::Freeze);
            }
            let waiting =
                matches!(session.policy, Policy::Bot { .. }) && !session.in_flight.is_empty();
            if tick < session.next_action || waiting {
                return None;
            }
            let view = pre.views.get(&session.link);
            let (keys, plan) = match session.policy {
                Policy::Random { end_game, .. } => (random_keys(rng, end_game), None),
                Policy::Bot {
                    noise,
                    end_game,
                    well,
                    ..
                } => bot_keys(view, session.plan, rng, noise, end_game, well),
            };
            session.plan = plan;
            session.next_action = tick + 1 + rng.below(session.policy.gap()) as u32;
            (keys != 0).then_some(Act::Send(keys))
        }
    }
}

// ---------------------------------------------------------------------------
// Seeds, reports, and shrinking

#[derive(Debug, Default)]
struct Outcome {
    stats: Stats,
    counts: BTreeMap<&'static str, u64>,
    violations: Vec<Violation>,
    panic: Option<(u32, String)>,
    trace: Vec<Step>,
    ticks: u32,
    order: String,
}

impl Outcome {
    fn failed(&self) -> bool {
        self.panic.is_some() || !self.counts.is_empty()
    }
}

fn install_panic_hook() {
    let previous = std::panic::take_hook();
    std::panic::set_hook(Box::new(move |info| {
        if let Ok(mut last) = PANIC.lock() {
            *last = Some(info.to_string());
        }
        if !QUIET.load(SeqCst) {
            previous(info);
        }
    }));
}

fn take_panic() -> String {
    PANIC
        .lock()
        .ok()
        .and_then(|mut last| last.take())
        .unwrap_or_else(|| "panic without a message".to_string())
}

fn first_line(text: &str) -> String {
    text.lines().next().unwrap_or_default().to_string()
}

/// Play one seed, from its random policies or from a trace, for at most
/// `ticks` ticks or until the target shows up
fn run_seed(
    seed: u64,
    slots: usize,
    script: Option<&[Step]>,
    ticks: u32,
    target: Option<&Target>,
) -> Outcome {
    let built = catch_unwind(AssertUnwindSafe(|| {
        Run::new(seed, slots, script, target.cloned())
    }));
    let mut run = match built {
        Ok(run) => run,
        Err(_) => {
            return Outcome {
                panic: Some((0, take_panic())),
                ..Outcome::default()
            };
        }
    };
    let result = catch_unwind(AssertUnwindSafe(|| {
        while run.tick < ticks && !run.done() {
            run.step();
        }
    }));
    let outcome = Outcome {
        stats: run.stats.clone(),
        counts: run.counts.clone(),
        violations: run.violations.clone(),
        panic: result.err().map(|_| (run.tick, take_panic())),
        trace: run.trace.clone(),
        ticks: run.tick,
        order: run.order.clone(),
    };
    if outcome.panic.is_some() {
        // The apps may be in any state after a panic, so leak whatever fails
        // to drop instead of aborting the process
        let quiet = QUIET.swap(true, SeqCst);
        let _ = catch_unwind(AssertUnwindSafe(move || drop(run)));
        QUIET.store(quiet, SeqCst);
    }
    outcome
}

fn hits(outcome: &Outcome, target: &Target) -> bool {
    match target {
        Target::Kind(kind) => outcome.counts.contains_key(*kind),
        Target::Panic(head) => outcome
            .panic
            .as_ref()
            .is_some_and(|(_, message)| first_line(message) == *head),
    }
}

fn print_violation(seed: u64, violation: &Violation) {
    println!(
        "VIOLATION seed {seed} tick {} slot {} kind {}",
        violation.tick,
        violation
            .finding
            .slot
            .map_or("-".to_string(), |slot| slot.to_string()),
        violation.finding.kind
    );
    println!("  {}", violation.finding.detail);
    if let Some(boards) = &violation.boards {
        println!("{boards}");
    }
}

/// Remove chunks of steps, halving the chunk size, while the target still
/// shows up
fn shrink(
    steps: Vec<Step>,
    reproduces: &dyn Fn(&[Step]) -> bool,
    started: Instant,
    budget: Duration,
) -> (Vec<Step>, usize) {
    let mut current = steps;
    let mut chunk = (current.len() / 2).max(1);
    let mut attempts = 0;
    loop {
        let mut start = 0;
        let mut removed = false;
        while start < current.len() && started.elapsed() < budget {
            let end = (start + chunk).min(current.len());
            let candidate: Vec<Step> = current[..start]
                .iter()
                .chain(&current[end..])
                .copied()
                .collect();
            attempts += 1;
            if reproduces(candidate.as_slice()) {
                current = candidate;
                removed = true;
            } else {
                start = end;
            }
        }
        if started.elapsed() >= budget || (chunk == 1 && !removed) {
            break;
        }
        chunk = (chunk / 2).max(1);
    }
    (current, attempts)
}

/// Renumber the slots that the steps use from 0, and move every step to one
/// tick after the previous one, keeping steps of the same tick together
fn compacted(steps: &[Step]) -> (usize, Vec<Step>) {
    let used: Vec<usize> = steps
        .iter()
        .map(|step| step.slot)
        .collect::<BTreeSet<_>>()
        .into_iter()
        .collect();
    let compact = steps
        .iter()
        .scan(None::<(u32, u32)>, |last, step| {
            let tick = match *last {
                Some((old, new)) if old == step.tick => new,
                Some((_, new)) => new + 1,
                None => 0,
            };
            *last = Some((step.tick, tick));
            Some(Step {
                tick,
                slot: used.binary_search(&step.slot).unwrap_or(step.slot),
                act: step.act,
            })
        })
        .collect();
    (used.len().max(1), compact)
}

/// Replay the trace up to the failing tick, shrink it, and print the result
fn minimize(seed: u64, slots: usize, trace: &[Step], target: &Target, tick: u32, budget: Duration) {
    let started = Instant::now();
    let limit = tick + 1;
    let steps: Vec<Step> = trace
        .iter()
        .copied()
        .filter(|step| step.tick <= tick)
        .collect();
    QUIET.store(true, SeqCst);
    let reproduces_in = |slots: usize, steps: &[Step]| {
        hits(
            &run_seed(seed, slots, Some(steps), limit, Some(target)),
            target,
        )
    };
    let reproduces = |steps: &[Step]| reproduces_in(slots, steps);
    let reproducible = reproduces(steps.as_slice());
    let (shrunk, attempts) = if reproducible {
        shrink(steps.clone(), &reproduces, started, budget)
    } else {
        (steps.clone(), 0)
    };
    // Close the gaps between the steps and drop the unused slots if the
    // problem still shows up
    let (compact_slots, compact) = compacted(&shrunk);
    let (slots, minimal) = if reproducible && reproduces_in(compact_slots, compact.as_slice()) {
        (compact_slots, compact)
    } else {
        (slots, shrunk)
    };
    QUIET.store(false, SeqCst);
    println!(
        "SHRINK seed {seed} {}: replay reproduces it: {}; {} -> {} steps in {attempts} replays, {:.1} s",
        target.key(),
        if reproducible { "yes" } else { "no" },
        steps.len(),
        minimal.len(),
        started.elapsed().as_secs_f64()
    );
    let script = Script {
        seed,
        slots,
        steps: minimal.clone(),
    };
    println!("--- trace ---\n{}\n--- end trace ---", script.render());
    if reproducible {
        let rerun = run_seed(seed, slots, Some(minimal.as_slice()), limit, Some(target));
        if let Target::Kind(kind) = target {
            rerun
                .violations
                .iter()
                .filter(|violation| violation.finding.kind == *kind)
                .take(1)
                .for_each(|violation| print_violation(seed, violation));
        }
        if let Some((tick, message)) = &rerun.panic {
            println!("PANIC seed {seed} tick {tick} (minimized trace)\n{message}");
        }
    }
}

fn report(
    seed: u64,
    slots: usize,
    outcome: &Outcome,
    shrunk: &mut BTreeSet<String>,
    shrink_left: &mut Duration,
) {
    if let Some((tick, message)) = &outcome.panic {
        println!("PANIC seed {seed} tick {tick}\n{message}");
    }
    if !outcome.counts.is_empty() {
        println!("COUNTS seed {seed}: {:?}", outcome.counts);
    }
    outcome
        .violations
        .iter()
        .take(MAX_BOARDS)
        .for_each(|violation| print_violation(seed, violation));
    let target = outcome
        .panic
        .as_ref()
        .map(|(tick, message)| (Target::Panic(first_line(message)), *tick))
        .or_else(|| {
            outcome
                .violations
                .first()
                .map(|violation| (Target::Kind(violation.finding.kind), violation.tick))
        });
    match target {
        Some((target, tick)) if !shrink_left.is_zero() && shrunk.insert(target.key()) => {
            let started = Instant::now();
            minimize(seed, slots, &outcome.trace, &target, tick, *shrink_left);
            *shrink_left = shrink_left.saturating_sub(started.elapsed());
        }
        _ => {}
    }
}

struct Settings {
    seeds: Vec<u64>,
    shard: u64,
    shards: u64,
    ticks: u32,
    budget: Duration,
    shrink: Duration,
    replay: Option<String>,
}

fn env<T: std::str::FromStr>(name: &str, default: T) -> T {
    std::env::var(name)
        .ok()
        .and_then(|value| value.parse().ok())
        .unwrap_or(default)
}

impl Settings {
    fn from_env() -> Settings {
        let base: u64 = env("FUZZ_SEED_BASE", 1);
        let count: u64 = env("FUZZ_SEEDS", 200);
        let shards: u64 = env::<u64>("FUZZ_SHARDS", 1).max(1);
        let shard: u64 = env("FUZZ_SHARD", 0);
        let seeds = match std::env::var("FUZZ_ONLY_SEED")
            .ok()
            .and_then(|seed| seed.parse().ok())
        {
            Some(seed) => vec![seed],
            None => (base..base + count)
                .filter(|seed| (seed - base) % shards == shard)
                .collect(),
        };
        Settings {
            seeds,
            shard,
            shards,
            ticks: env("FUZZ_TICKS", 20_000),
            budget: Duration::from_secs(env("FUZZ_BUDGET_SECS", 540)),
            shrink: Duration::from_secs(env("FUZZ_SHRINK_SECS", 180)),
            replay: std::env::var("FUZZ_REPLAY").ok(),
        }
    }
}

fn fuzz_seeds(settings: &Settings) -> usize {
    let started = Instant::now();
    let mut shrink_left = settings.shrink;
    let mut shrunk: BTreeSet<String> = BTreeSet::new();
    let mut total = Stats::default();
    let mut counts: BTreeMap<&'static str, u64> = BTreeMap::new();
    let mut orders: BTreeMap<String, u64> = BTreeMap::new();
    let mut played = 0;
    let mut failing = 0;
    for &seed in &settings.seeds {
        if started.elapsed() >= settings.budget {
            break;
        }
        let slots = 1 + Rng::new(seed ^ 0x5eed).below(3) as usize;
        let began = Instant::now();
        let outcome = run_seed(seed, slots, None, settings.ticks, None);
        played += 1;
        total = total.merged(&outcome.stats);
        outcome
            .counts
            .iter()
            .for_each(|(&kind, &count)| *counts.entry(kind).or_default() += count);
        *orders.entry(outcome.order.clone()).or_default() += 1;
        println!(
            "seed {seed}: {slots} slots, input observers {}, {} ticks in {:.1} s, {}, {}",
            outcome.order,
            outcome.ticks,
            began.elapsed().as_secs_f64(),
            if outcome.failed() { "FAILED" } else { "ok" },
            outcome.stats
        );
        if outcome.failed() {
            failing += 1;
            report(seed, slots, &outcome, &mut shrunk, &mut shrink_left);
        }
    }
    println!(
        "SUMMARY shard {}/{}: played {played} of {} seeds in {:.0} s, failing {failing}; {total}",
        settings.shard,
        settings.shards,
        settings.seeds.len(),
        started.elapsed().as_secs_f64()
    );
    println!(
        "SUMMARY shard {}/{} violations by kind: {counts:?}",
        settings.shard, settings.shards
    );
    println!(
        "ORDERS shard {}/{}: input observer orders by seed {orders:?}; order-dependent inputs {}, explained by every one of the modeled orders {}",
        settings.shard,
        settings.shards,
        total.ambiguous,
        total.orders()
    );
    failing
}

fn replay_file(path: &str) -> usize {
    let text =
        std::fs::read_to_string(path).unwrap_or_else(|error| panic!("cannot read {path}: {error}"));
    let script =
        Script::parse(&text).unwrap_or_else(|| panic!("{path} is not a trace from this harness"));
    let last = script.steps.iter().map(|step| step.tick).max().unwrap_or(0);
    let outcome = run_seed(
        script.seed,
        script.slots,
        Some(script.steps.as_slice()),
        last + env("FUZZ_REPLAY_TICKS", 2000),
        None,
    );
    println!(
        "REPLAY seed {} with {} slots and {} steps: {} ticks, input observers {}, {}",
        script.seed,
        script.slots,
        script.steps.len(),
        outcome.ticks,
        outcome.order,
        outcome.stats
    );
    if let Some((tick, message)) = &outcome.panic {
        println!("PANIC seed {} tick {tick}\n{message}", script.seed);
    }
    if !outcome.counts.is_empty() {
        println!("COUNTS seed {}: {:?}", script.seed, outcome.counts);
    }
    outcome
        .violations
        .iter()
        .for_each(|violation| print_violation(script.seed, violation));
    usize::from(outcome.failed())
}

#[test]
#[ignore = "long-running fuzzer; run it with --ignored"]
fn fuzz() {
    install_panic_hook();
    let settings = Settings::from_env();
    let failing = match &settings.replay {
        Some(path) => replay_file(path),
        None => fuzz_seeds(&settings),
    };
    assert_eq!(
        failing, 0,
        "{failing} seeds or traces failed; see the reports above"
    );
}

#[test]
#[ignore = "prints the order in which the input observers run"]
fn observer_order() {
    let mut production = App::new();
    production
        .add_plugins((MinimalPlugins, bevy::log::LogPlugin::default()))
        .add_plugins(ServerPlugins {
            tick_duration: frame(),
        })
        .insert_resource(GameConfig::default())
        .add_plugins(ProtocolPlugin)
        .add_plugins(ServerPlugin);
    println!(
        "ORDER production server (main.rs): {}",
        input_observer_order(production.world())
    );
    let replay = super::net::Runner::new(GameConfig {
        bag: BagType::Deterministic,
        ..default()
    });
    println!(
        "ORDER replay tests (tests/net.rs): {}",
        input_observer_order(replay.server.world())
    );
    (0..SHIFTS as usize).for_each(|shift| {
        println!(
            "ORDER fuzz server with {shift} empty entities: {}",
            input_observer_order(fuzz_server(GameConfig::default(), shift).world())
        )
    });
}
