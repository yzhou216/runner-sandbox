// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

//! Headless load generator for the milestone-2 game server.
//!
//! Each virtual client is its own Bevy app with lightyear's client plugins and
//! the game's protocol, and it connects over WebSocket with the same entity
//! that the browser client spawns.  The apps share one thread and one tokio
//! runtime, and the main loop updates each of them in turn at the game's fixed
//! rate.  A client sends a heartbeat every second and, unless it is passive,
//! inputs: random ones, or with `--play stack`, the moves that place each piece
//! where a line-clearing heuristic chooses.  When its lifetime ends, it
//! disconnects cleanly, goes silent until the server drops it, or stays.  A
//! slot whose client ended starts a new one after a delay, so a slot whose game
//! is over reconnects, as the browser client does.
//!
//! The process writes one CSV row per second with its totals, one row per
//! event, and one row per finished client.

use aeronet_io::Session;
use bevy::app::PluginsState;
use bevy::prelude::*;
use clap::{Parser, ValueEnum};
use common::FIXED_TIMESTEP_HZ;
use common::board::Block;
use common::data::{
    Active, BOARD_HEIGHT, BOARD_WIDTH, Cell, HARD_DROP_GRAVITY, INVISIBLE_ROWS, Obstacle,
    SharedGameState, Tetromino,
};
use common::protocol::{Heartbeat, Input, InputChannel, Inputs, ProtocolPlugin};
use core::net::SocketAddr;
use core::time::Duration;
use lightyear::prelude::client::*;
use lightyear::prelude::*;
use lightyear::websocket::prelude::WebSocketRuntime;
use rand::rngs::StdRng;
use rand::{Rng, SeedableRng};
use std::collections::{HashSet, VecDeque};
use std::fs::File;
use std::io::{BufWriter, Write};
use std::net::Ipv4Addr;
use std::path::PathBuf;
use std::sync::Once;
use std::time::{Instant, SystemTime, UNIX_EPOCH};

/// What a client does when its lifetime ends
#[derive(ValueEnum, Clone, Copy, Debug, PartialEq, Eq)]
enum Exit {
    /// Keep playing until the end of the run
    Stay,
    /// Disconnect cleanly
    Clean,
    /// Stop sending heartbeats and inputs, and wait for the server to drop it
    Silent,
}

/// How an active client chooses its inputs
#[derive(ValueEnum, Clone, Copy, Debug, PartialEq, Eq)]
enum Play {
    /// Random inputs at `--input-hz`
    Random,
    /// Place each piece with a line-clearing heuristic, and keep one cell of
    /// the bottom row empty so that every cleared line has blocks below it
    Stack,
}

/// Command-line arguments
#[derive(Parser, Debug, Clone)]
struct Args {
    /// Address of the game server
    #[arg(long, default_value = "127.0.0.1:1337")]
    server: SocketAddr,
    /// Number of client slots
    #[arg(long, default_value_t = 1)]
    clients: usize,
    /// Length of the run in seconds
    #[arg(long, default_value_t = 60.0)]
    duration: f64,
    /// Seconds over which the slots start their first clients
    #[arg(long, default_value_t = 2.0)]
    ramp: f64,
    /// Seconds between heartbeats
    #[arg(long, default_value_t = 1.0)]
    heartbeat: f64,
    /// Input messages per second of an active client
    #[arg(long, default_value_t = 4.0)]
    input_hz: f64,
    /// How an active client chooses its inputs
    #[arg(long, value_enum, default_value_t = Play::Random)]
    play: Play,
    /// Fraction of the slots whose clients send only heartbeats
    #[arg(long, default_value_t = 0.0)]
    passive: f64,
    /// What a client does when its lifetime ends
    #[arg(long, value_enum, default_value_t = Exit::Stay)]
    exit: Exit,
    /// Shortest lifetime in seconds
    #[arg(long, default_value_t = 5.0)]
    min_life: f64,
    /// Longest lifetime in seconds
    #[arg(long, default_value_t = 20.0)]
    max_life: f64,
    /// Seconds before a slot starts a new client
    #[arg(long, default_value_t = 1.0)]
    respawn_delay: f64,
    /// Seconds a silent client waits for the server to drop it
    #[arg(long, default_value_t = 20.0)]
    stale_wait: f64,
    /// Label written to every row
    #[arg(long, default_value = "loadgen")]
    label: String,
    /// Seed of the random inputs and lifetimes
    #[arg(long, default_value_t = 1)]
    seed: u64,
    /// CSV file for the totals, one row per second
    #[arg(long)]
    csv: Option<PathBuf>,
    /// CSV file for the events
    #[arg(long)]
    events: Option<PathBuf>,
    /// CSV file for the finished clients
    #[arg(long)]
    summary: Option<PathBuf>,
}

/// Address of the game server
#[derive(Resource)]
struct Target(SocketAddr);

/// The lightyear client entity, once spawned
#[derive(Resource, Default)]
struct ClientEntity(Option<Entity>);

/// Traffic and replication counters of a client
#[derive(Resource, Default, Clone, Copy)]
struct Traffic {
    bytes_recv: u64,
    bytes_sent: u64,
    packets_recv: u64,
    packets_sent: u64,
    state_updates: u64,
    piece_updates: u64,
    blocks_added: u64,
    block_changes: u64,
    lines_cleared: u64,
}

impl Traffic {
    fn plus(self, other: Self) -> Self {
        Self {
            bytes_recv: self.bytes_recv + other.bytes_recv,
            bytes_sent: self.bytes_sent + other.bytes_sent,
            packets_recv: self.packets_recv + other.packets_recv,
            packets_sent: self.packets_sent + other.packets_sent,
            state_updates: self.state_updates + other.state_updates,
            piece_updates: self.piece_updates + other.piece_updates,
            blocks_added: self.blocks_added + other.blocks_added,
            block_changes: self.block_changes + other.block_changes,
            lines_cleared: self.lines_cleared + other.lines_cleared,
        }
    }
}

/// Spawn the lightyear client entity as the browser client does
fn spawn_client(mut commands: Commands, target: Res<Target>, mut spawned: ResMut<ClientEntity>) {
    let client = commands
        .spawn((
            RawClient,
            LocalAddr(SocketAddr::new(Ipv4Addr::LOCALHOST.into(), 0)),
            PeerAddr(target.0),
            WebSocketClientIo::from_addr(
                ClientConfig::builder().with_no_encryption().disable_nagle(),
                WebSocketScheme::Plain,
            ),
            Link::new(None),
            ReplicationReceiver::default(),
        ))
        .id();
    commands.trigger(Connect { entity: client });
    spawned.0 = Some(client);
}

/// Count the replicated components that changed in this frame, and keep the
/// number of lines cleared in the current game
fn count_replication(
    states: Query<Ref<SharedGameState>>,
    pieces: Query<Ref<Tetromino>>,
    blocks: Query<Ref<Block>>,
    mut traffic: ResMut<Traffic>,
) {
    traffic.state_updates += states.iter().filter(|state| state.is_changed()).count() as u64;
    traffic.piece_updates += pieces.iter().filter(|piece| piece.is_changed()).count() as u64;
    traffic.blocks_added += blocks.iter().filter(|block| block.is_added()).count() as u64;
    traffic.block_changes += blocks
        .iter()
        .filter(|block| block.is_changed() && !block.is_added())
        .count() as u64;
    traffic.lines_cleared = states
        .iter()
        .map(|state| u64::from(state.lines_cleared))
        .fold(traffic.lines_cleared, u64::max);
}

/// Copy the IO layer's packet statistics
fn record_traffic(sessions: Query<&Session>, mut traffic: ResMut<Traffic>) {
    if let Some(session) = sessions.iter().next() {
        let stats = session.stats;
        traffic.bytes_recv = stats.bytes_recv.0 as u64;
        traffic.bytes_sent = stats.bytes_sent.0 as u64;
        traffic.packets_recv = stats.packets_recv.0 as u64;
        traffic.packets_sent = stats.packets_sent.0 as u64;
    }
}

/// Logging goes to the first app only, because it installs a global subscriber
static LOGGING: Once = Once::new();

/// Build the app of one virtual client and finish its plugins
fn build_app(target: SocketAddr, runtime: &WebSocketRuntime) -> App {
    let mut app = App::new();
    app.add_plugins(MinimalPlugins);
    LOGGING.call_once(|| {
        app.add_plugins(bevy::log::LogPlugin {
            level: bevy::log::Level::WARN,
            ..default()
        });
    });
    app.insert_resource(runtime.clone())
        .add_plugins(ClientPlugins {
            tick_duration: Duration::from_secs_f64(1.0 / FIXED_TIMESTEP_HZ),
        })
        .add_plugins(ProtocolPlugin)
        .insert_resource(Target(target))
        .init_resource::<ClientEntity>()
        .init_resource::<Traffic>()
        .add_systems(Startup, spawn_client)
        .add_systems(Update, count_replication)
        .add_systems(Last, record_traffic);
    if app.plugins_state() != PluginsState::Cleaned {
        while app.plugins_state() == PluginsState::Adding {
            bevy::tasks::tick_global_task_pools_on_main_thread();
        }
        app.finish();
        app.cleanup();
    }
    app
}

/// Where a virtual client is in its life
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Phase {
    Connecting,
    Active,
    Silent,
    Leaving,
    Done,
}

/// One connection of a slot, with its own app
struct Virtual {
    id: u64,
    passive: bool,
    app: App,
    created: Instant,
    connected_at: Option<Instant>,
    life: Option<Duration>,
    phase: Phase,
    phase_since: Instant,
    next_heartbeat: Instant,
    next_input: Instant,
    last_heartbeat: Option<Instant>,
    heartbeats: u64,
    inputs: u64,
    end: &'static str,
    /// Active piece and when it was first seen, for the stacking strategy
    piece: Option<(Entity, Instant)>,
    /// Last piece that the stacking strategy moved
    placed: Option<Entity>,
    /// Inputs that the stacking strategy has yet to send, one per frame
    queued: VecDeque<Input>,
    /// When the stacking strategy last toggled hard drop
    toggled: Option<Instant>,
}

impl Virtual {
    fn client(&self) -> Option<Entity> {
        self.app.world().resource::<ClientEntity>().0
    }

    fn connected(&self) -> bool {
        self.client()
            .is_some_and(|client| self.app.world().get::<Connected>(client).is_some())
    }

    fn disconnect_reason(&self) -> String {
        self.client()
            .and_then(|client| self.app.world().get::<Disconnected>(client))
            .and_then(|disconnected| disconnected.reason.clone())
            .unwrap_or_default()
    }

    fn traffic(&self) -> Traffic {
        *self.app.world().resource::<Traffic>()
    }

    fn send_heartbeat(&mut self) -> bool {
        let Some(client) = self.client() else {
            return false;
        };
        self.app
            .world_mut()
            .get_mut::<MessageSender<Heartbeat>>(client)
            .map(|mut sender| sender.send::<Heartbeat>(Heartbeat))
            .is_some()
    }

    fn send_inputs(&mut self, inputs: Inputs) -> bool {
        let Some(client) = self.client() else {
            return false;
        };
        self.app
            .world_mut()
            .get_mut::<MessageSender<Inputs>>(client)
            .map(|mut sender| sender.send::<InputChannel>(inputs))
            .is_some()
    }

    fn disconnect(&mut self) {
        if let Some(client) = self.client() {
            self.app.world_mut().trigger(Disconnect { entity: client });
        }
    }

    /// Send the next queued input of the stacking strategy, or plan the moves
    /// of a new active piece, and return the number of input messages sent.
    ///
    /// The input channel is sequenced, so of the messages that the server reads
    /// together it keeps only the newest.  The strategy therefore sends one
    /// input per frame, which puts each in a packet of its own.
    fn play_stack(&mut self, now: Instant) -> u64 {
        if let Some(input) = self.queued.pop_front() {
            return u64::from(self.send_inputs(Inputs(HashSet::from([input]))));
        }
        let world = self.app.world_mut();
        let Some((entity, piece)) = world
            .query_filtered::<(Entity, &Tetromino), With<Active>>()
            .iter(world)
            .next()
            .map(|(entity, piece)| (entity, *piece))
        else {
            return 0;
        };
        if self.placed == Some(entity) {
            return 0;
        }
        let seen = match self.piece {
            Some((seen, at)) if seen == entity => at,
            _ => {
                self.piece = Some((entity, now));
                now
            }
        };
        if now - seen < PLAN_DELAY {
            return 0;
        }
        let obstacles: HashSet<Cell> = world
            .query_filtered::<&Block, With<Obstacle>>()
            .iter(world)
            .map(|block| block.cell)
            .collect();
        // Turn hard drop on, and again if the replicated state still shows it
        // off a while after the last toggle
        let hard_drop = world
            .query::<&SharedGameState>()
            .iter(world)
            .next()
            .is_some_and(|state| state.hard_drop);
        let toggle = !hard_drop
            && self
                .toggled
                .is_none_or(|at| now - at > Duration::from_secs(1));
        if toggle {
            self.toggled = Some(now);
        }
        self.placed = Some(entity);
        self.queued = toggle
            .then_some(Input::HardDrop)
            .into_iter()
            .chain(best_placement(piece, &obstacles).map_or_else(Vec::new, placement_inputs))
            .collect();
        0
    }
}

/// Inputs with their relative weights, without the one that ends the game
const WEIGHTED_INPUTS: [(Input, u32); 6] = [
    (Input::Left, 15),
    (Input::Right, 15),
    (Input::Rotate, 15),
    (Input::Down, 10),
    (Input::Hold, 4),
    (Input::HardDrop, 1),
];

fn random_input(rng: &mut StdRng) -> Input {
    let total: u32 = WEIGHTED_INPUTS.iter().map(|(_, weight)| weight).sum();
    let pick = rng.random_range(0..total);
    WEIGHTED_INPUTS
        .iter()
        .scan(0, |below, &(input, weight)| {
            *below += weight;
            Some((input, *below))
        })
        .find(|&(_, below)| pick < below)
        .map_or(Input::Left, |(input, _)| input)
}

fn random_inputs(rng: &mut StdRng) -> Inputs {
    let count = rng.random_range(1..=2);
    Inputs((0..count).map(|_| random_input(rng)).collect::<HashSet<_>>())
}

/// Random duration between the bounds, in seconds
fn between(rng: &mut StdRng, low: f64, high: f64) -> Duration {
    Duration::from_secs_f64(if high > low {
        rng.random_range(low..high)
    } else {
        low
    })
}

/// Exponentially distributed gap with the given rate
fn gap(rng: &mut StdRng, rate_hz: f64) -> Duration {
    let uniform: f64 = rng.random_range(f64::EPSILON..1.0);
    Duration::from_secs_f64((-uniform.ln() / rate_hz).min(5.0 / rate_hz))
}

/// Columns of the board
const COLUMNS: i32 = BOARD_WIDTH as i32;
/// Rows of the board, with the hidden rows at the top
const ROWS: i32 = (BOARD_HEIGHT + INVISIBLE_ROWS) as i32;
/// Cell that the stacking strategy keeps empty, so that the bottom row never
/// clears
const RESERVED: Cell = Cell(COLUMNS - 1, 0);
/// Time between the first sight of a piece and its moves, so that the
/// obstacles from the previous piece have arrived
const PLAN_DELAY: Duration = Duration::from_millis(50);
/// Down inputs per piece, enough to drop through the whole board in hard drop
/// mode
const DROPS: usize = ROWS as usize / HARD_DROP_GRAVITY as usize + 1;

/// Placement of the active piece: clockwise turns, then columns to move, then
/// a drop
#[derive(Clone, Copy, Debug)]
struct Placement {
    turns: usize,
    shift: i32,
}

/// Return the piece changed by the function if the result fits, as the server
/// applies an input
fn moved(
    piece: Tetromino,
    blocked: &HashSet<Cell>,
    change: impl Fn(&mut Tetromino),
) -> Option<Tetromino> {
    let mut next = piece;
    change(&mut next);
    (next.in_bounds() && next.cells().iter().all(|cell| !blocked.contains(cell))).then_some(next)
}

/// Return where the piece stops when it drops
fn dropped(piece: Tetromino, blocked: &HashSet<Cell>) -> Tetromino {
    std::iter::successors(Some(piece), |current| {
        moved(*current, blocked, |next| next.shift(0, -1))
    })
    .last()
    .unwrap_or(piece)
}

/// Score of the board after the piece lands, with the features and weights of
/// Pierre Dellacherie's heuristic: landing height, eroded piece cells, row and
/// column transitions, holes, and wells.  The reserved cell counts as filled,
/// except for complete lines.
fn score(obstacles: &HashSet<Cell>, landed: &Tetromino) -> f64 {
    let cells: HashSet<Cell> = obstacles.iter().chain(landed.cells()).copied().collect();
    let full: Vec<i32> = (0..ROWS)
        .filter(|&y| (0..COLUMNS).all(|x| cells.contains(&Cell(x, y))))
        .collect();
    let eroded = full.len()
        * landed
            .cells()
            .iter()
            .filter(|cell| full.contains(&cell.1))
            .count();
    let rows = landed.cells().iter().map(|cell| cell.1);
    let landing = f64::from(rows.clone().min().unwrap_or(0) + rows.max().unwrap_or(0)) / 2.0;
    let after: HashSet<Cell> = cells
        .iter()
        .chain([&RESERVED])
        .filter(|cell| !full.contains(&cell.1))
        .map(|&Cell(x, y)| Cell(x, y - full.iter().filter(|&&line| line < y).count() as i32))
        .collect();
    // Walls and the floor count as filled
    let filled = |x: i32, y: i32| !(0..COLUMNS).contains(&x) || y < 0 || after.contains(&Cell(x, y));
    let row_transitions = (0..ROWS)
        .flat_map(|y| (0..=COLUMNS).map(move |x| (x, y)))
        .filter(|&(x, y)| filled(x - 1, y) != filled(x, y))
        .count();
    let column_transitions = (0..COLUMNS)
        .flat_map(|x| (0..ROWS).map(move |y| (x, y)))
        .filter(|&(x, y)| filled(x, y - 1) != filled(x, y))
        .count();
    let holes = (0..COLUMNS)
        .map(|x| {
            let height = (0..ROWS).rev().find(|&y| filled(x, y)).map_or(0, |y| y + 1);
            (0..height).filter(|&y| !filled(x, y)).count()
        })
        .sum::<usize>();
    let wells: i32 = (0..COLUMNS)
        .map(|x| {
            (0..ROWS)
                .rev()
                .fold((0, 0), |(depth, sum), y| {
                    if !filled(x, y) && filled(x - 1, y) && filled(x + 1, y) {
                        (depth + 1, sum + depth + 1)
                    } else {
                        (0, sum)
                    }
                })
                .1
        })
        .sum();
    -landing + eroded as f64
        - row_transitions as f64
        - column_transitions as f64
        - 4.0 * holes as f64
        - f64::from(wells)
}

/// Return the placement with the best score among the rotations and columns
/// that the piece reaches
fn best_placement(piece: Tetromino, obstacles: &HashSet<Cell>) -> Option<Placement> {
    let blocked: HashSet<Cell> = obstacles.iter().copied().chain([RESERVED]).collect();
    let blocked = &blocked;
    std::iter::successors(Some(piece), |current| {
        moved(*current, blocked, Tetromino::rotate)
    })
    .take(4)
    .enumerate()
    .flat_map(|(turns, turned)| {
        let slide = move |step: i32| {
            std::iter::successors(Some((0, turned)), move |&(shift, current)| {
                moved(current, blocked, |next| next.shift(step, 0)).map(|next| (shift + step, next))
            })
        };
        slide(-1).chain(slide(1).skip(1)).map(move |(shift, placed)| {
            let placement = Placement { turns, shift };
            (placement, score(obstacles, &dropped(placed, blocked)))
        })
    })
    .max_by(|a, b| a.1.total_cmp(&b.1))
    .map(|(placement, _)| placement)
}

/// Inputs that carry out the placement in hard drop mode, one per message
fn placement_inputs(placement: Placement) -> Vec<Input> {
    let side = if placement.shift < 0 {
        Input::Left
    } else {
        Input::Right
    };
    std::iter::repeat_n(Input::Rotate, placement.turns)
        .chain(std::iter::repeat_n(side, placement.shift.unsigned_abs() as usize))
        .chain(std::iter::repeat_n(Input::Down, DROPS))
        .collect()
}

/// A slot keeps one client, and starts a new one when it ends
struct Slot {
    passive: bool,
    client: Option<Virtual>,
    start_at: Instant,
}

/// Output files
struct Output {
    csv: Option<BufWriter<File>>,
    events: Option<BufWriter<File>>,
    summary: Option<BufWriter<File>>,
}

fn create(path: &Option<PathBuf>, header: &str) -> Option<BufWriter<File>> {
    path.as_ref().map(|path| {
        let mut file = BufWriter::new(File::create(path).expect("could not create the output"));
        writeln!(file, "{header}").expect("could not write the output");
        file
    })
}

fn wall() -> f64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0.0, |since| since.as_secs_f64())
}

/// Totals of one process
#[derive(Default)]
struct Totals {
    created: u64,
    connects: u64,
    drops: u64,
    clean_leaves: u64,
    stale_drops: u64,
    stale_missed: u64,
    timeouts: u64,
    heartbeats: u64,
    inputs: u64,
    finished: Traffic,
}

struct Loadgen {
    args: Args,
    rng: StdRng,
    runtime: WebSocketRuntime,
    start: Instant,
    next_id: u64,
    totals: Totals,
    out: Output,
}

impl Loadgen {
    fn event(&mut self, client: &Virtual, event: &str, value: f64, detail: &str) {
        let t = self.start.elapsed().as_secs_f64();
        let label = &self.args.label;
        let id = client.id;
        let detail = detail.replace([',', '\n'], ";");
        if let Some(file) = self.out.events.as_mut() {
            writeln!(file, "{t:.3},{:.3},{label},{id},{event},{value:.3},{detail}", wall())
                .expect("could not write an event");
        }
    }

    fn new_client(&mut self, passive: bool) -> Virtual {
        let now = Instant::now();
        let id = self.next_id;
        self.next_id += 1;
        self.totals.created += 1;
        let life = match self.args.exit {
            Exit::Stay => None,
            Exit::Clean | Exit::Silent => Some(between(
                &mut self.rng,
                self.args.min_life,
                self.args.max_life,
            )),
        };
        let first_heartbeat = between(&mut self.rng, 0.0, self.args.heartbeat.min(1.0));
        let first_input = gap(&mut self.rng, self.args.input_hz.max(0.01));
        Virtual {
            id,
            passive,
            app: build_app(self.args.server, &self.runtime),
            created: now,
            connected_at: None,
            life,
            phase: Phase::Connecting,
            phase_since: now,
            next_heartbeat: now + first_heartbeat,
            next_input: now + first_input,
            last_heartbeat: None,
            heartbeats: 0,
            inputs: 0,
            end: "",
            piece: None,
            placed: None,
            queued: VecDeque::new(),
            toggled: None,
        }
    }

    /// Update one client and move it through its phases
    fn step(&mut self, client: &mut Virtual) {
        client.app.update();
        let now = Instant::now();
        let connected = client.connected();
        let in_phase = now - client.phase_since;
        match client.phase {
            Phase::Connecting if connected => {
                client.connected_at = Some(now);
                client.phase = Phase::Active;
                client.phase_since = now;
                self.totals.connects += 1;
                let waited = (now - client.created).as_secs_f64();
                self.event(client, "connected", waited, "");
            }
            Phase::Connecting if in_phase > Duration::from_secs(10) => {
                self.totals.timeouts += 1;
                let reason = client.disconnect_reason();
                self.event(client, "connect_timeout", in_phase.as_secs_f64(), &reason);
                client.end = "timeout";
                client.phase = Phase::Done;
            }
            Phase::Connecting => {}
            Phase::Active if !connected => {
                self.totals.drops += 1;
                let reason = client.disconnect_reason();
                let alive = client
                    .connected_at
                    .map_or(0.0, |at| (now - at).as_secs_f64());
                self.event(client, "dropped", alive, &reason);
                client.end = "dropped";
                client.phase = Phase::Done;
            }
            Phase::Active => {
                let alive = client.connected_at.map_or(Duration::ZERO, |at| now - at);
                if client.life.is_some_and(|life| alive >= life) {
                    match self.args.exit {
                        Exit::Stay => {}
                        Exit::Clean => {
                            client.disconnect();
                            client.phase = Phase::Leaving;
                            client.phase_since = now;
                            self.event(client, "disconnect", alive.as_secs_f64(), "");
                        }
                        Exit::Silent => {
                            client.phase = Phase::Silent;
                            client.phase_since = now;
                            self.event(client, "silent", alive.as_secs_f64(), "");
                        }
                    }
                    return;
                }
                if now >= client.next_heartbeat && client.send_heartbeat() {
                    client.heartbeats += 1;
                    self.totals.heartbeats += 1;
                    client.last_heartbeat = Some(now);
                    client.next_heartbeat += Duration::from_secs_f64(self.args.heartbeat);
                    if client.next_heartbeat < now {
                        client.next_heartbeat = now + Duration::from_secs_f64(self.args.heartbeat);
                    }
                }
                let random = self.args.play == Play::Random;
                if !client.passive && random && self.args.input_hz > 0.0 && now >= client.next_input
                {
                    let inputs = random_inputs(&mut self.rng);
                    if client.send_inputs(inputs) {
                        client.inputs += 1;
                        self.totals.inputs += 1;
                    }
                    client.next_input = now + gap(&mut self.rng, self.args.input_hz);
                }
                if !client.passive && !random {
                    let sent = client.play_stack(now);
                    client.inputs += sent;
                    self.totals.inputs += sent;
                }
            }
            Phase::Silent if !connected => {
                self.totals.stale_drops += 1;
                let since = client
                    .last_heartbeat
                    .map_or(in_phase, |at| now - at)
                    .as_secs_f64();
                let reason = client.disconnect_reason();
                self.event(client, "stale_dropped", since, &reason);
                client.end = "stale_dropped";
                client.phase = Phase::Done;
            }
            Phase::Silent if in_phase.as_secs_f64() > self.args.stale_wait => {
                self.totals.stale_missed += 1;
                let since = client
                    .last_heartbeat
                    .map_or(in_phase, |at| now - at)
                    .as_secs_f64();
                self.event(client, "stale_not_dropped", since, "");
                client.end = "stale_not_dropped";
                client.phase = Phase::Done;
            }
            Phase::Silent => {}
            Phase::Leaving if in_phase > Duration::from_millis(300) => {
                self.totals.clean_leaves += 1;
                self.event(client, "left", in_phase.as_secs_f64(), "");
                client.end = "left";
                client.phase = Phase::Done;
            }
            Phase::Leaving | Phase::Done => {}
        }
    }

    /// Record a finished client
    fn finish(&mut self, client: &Virtual) {
        let traffic = client.traffic();
        self.totals.finished = self.totals.finished.plus(traffic);
        let connected_s = client
            .connected_at
            .map_or(0.0, |at| (client.phase_since.max(at) - at).as_secs_f64());
        let connected_s = if client.end == "running" {
            client
                .connected_at
                .map_or(0.0, |at| at.elapsed().as_secs_f64())
        } else {
            connected_s
        };
        let label = &self.args.label;
        let exit = format!("{:?}", self.args.exit).to_lowercase();
        if let Some(file) = self.out.summary.as_mut() {
            writeln!(
                file,
                "{label},{},{},{exit},{},{connected_s:.3},{},{},{},{},{},{},{},{},{},{},{}",
                client.id,
                client.passive,
                client.end,
                traffic.bytes_recv,
                traffic.bytes_sent,
                traffic.packets_recv,
                traffic.packets_sent,
                traffic.state_updates,
                traffic.piece_updates,
                traffic.blocks_added,
                traffic.block_changes,
                traffic.lines_cleared,
                client.heartbeats,
                client.inputs,
            )
            .expect("could not write a summary");
        }
    }

    fn write_totals(&mut self, slots: &[Slot], loop_mean_ms: f64, loop_max_ms: f64, frames: u64) {
        let t = self.start.elapsed().as_secs_f64();
        let alive: Vec<&Virtual> = slots.iter().filter_map(|slot| slot.client.as_ref()).collect();
        let connected = alive
            .iter()
            .filter(|client| matches!(client.phase, Phase::Active | Phase::Silent))
            .count();
        let silent = alive
            .iter()
            .filter(|client| client.phase == Phase::Silent)
            .count();
        let traffic = alive
            .iter()
            .map(|client| client.traffic())
            .fold(self.totals.finished, Traffic::plus);
        let totals = &self.totals;
        let label = &self.args.label;
        if let Some(file) = self.out.csv.as_mut() {
            writeln!(
                file,
                "{t:.3},{:.3},{label},{},{},{connected},{silent},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{},{loop_mean_ms:.3},{loop_max_ms:.3},{frames}",
                wall(),
                slots.len(),
                alive.len(),
                totals.created,
                totals.connects,
                totals.drops,
                totals.clean_leaves,
                totals.stale_drops,
                totals.stale_missed,
                totals.timeouts,
                totals.heartbeats,
                totals.inputs,
                traffic.bytes_recv,
                traffic.bytes_sent,
                traffic.packets_recv,
                traffic.packets_sent,
                traffic.state_updates,
                traffic.piece_updates,
                traffic.blocks_added,
                traffic.block_changes,
                traffic.lines_cleared,
            )
            .expect("could not write the totals");
            file.flush().expect("could not flush the totals");
        }
        if let Some(file) = self.out.events.as_mut() {
            file.flush().expect("could not flush the events");
        }
        if let Some(file) = self.out.summary.as_mut() {
            file.flush().expect("could not flush the summary");
        }
    }
}

fn main() {
    let args = Args::parse();
    let out = Output {
        csv: create(
            &args.csv,
            "t,wall,label,slots,alive,connected,silent,created,connects,drops,clean_leaves,\
             stale_drops,stale_missed,timeouts,heartbeats,inputs,bytes_recv,bytes_sent,\
             packets_recv,packets_sent,state_updates,piece_updates,blocks_added,block_changes,\
             lines_cleared,loop_mean_ms,loop_max_ms,frames",
        ),
        events: create(&args.events, "t,wall,label,id,event,value,detail"),
        summary: create(
            &args.summary,
            "label,id,passive,exit,end,connected_s,bytes_recv,bytes_sent,packets_recv,\
             packets_sent,state_updates,piece_updates,blocks_added,block_changes,lines_cleared,\
             heartbeats,inputs",
        ),
    };
    let start = Instant::now();
    let passive_slots = (args.passive * args.clients as f64).round() as usize;
    let mut slots: Vec<Slot> = (0..args.clients)
        .map(|index| Slot {
            passive: index < passive_slots,
            client: None,
            start_at: start
                + Duration::from_secs_f64(args.ramp * index as f64 / args.clients.max(1) as f64),
        })
        .collect();
    let duration = Duration::from_secs_f64(args.duration);
    let respawn_delay = Duration::from_secs_f64(args.respawn_delay);
    let period = Duration::from_secs_f64(1.0 / FIXED_TIMESTEP_HZ);
    let mut loadgen = Loadgen {
        rng: StdRng::seed_from_u64(args.seed),
        runtime: WebSocketRuntime::default(),
        start,
        next_id: args.seed * 1_000_000,
        totals: Totals::default(),
        out,
        args,
    };
    println!(
        "loadgen {}: {} clients ({} passive) to {} for {:?}",
        loadgen.args.label,
        slots.len(),
        passive_slots,
        loadgen.args.server,
        duration
    );

    let mut next_frame = start;
    let mut next_report = start + Duration::from_secs(1);
    let (mut frames, mut loop_sum, mut loop_max) = (0u64, Duration::ZERO, Duration::ZERO);
    while start.elapsed() < duration {
        let frame_start = Instant::now();
        for slot in slots.iter_mut() {
            if slot.client.is_none() && frame_start >= slot.start_at {
                slot.client = Some(loadgen.new_client(slot.passive));
            }
            let finished = slot.client.as_mut().is_some_and(|client| {
                loadgen.step(client);
                client.phase == Phase::Done
            });
            if finished && let Some(client) = slot.client.take() {
                loadgen.finish(&client);
                slot.start_at = Instant::now() + respawn_delay;
            }
        }
        let busy = frame_start.elapsed();
        frames += 1;
        loop_sum += busy;
        loop_max = loop_max.max(busy);
        let now = Instant::now();
        if now >= next_report {
            let mean_ms = loop_sum.as_secs_f64() * 1e3 / frames.max(1) as f64;
            loadgen.write_totals(&slots, mean_ms, loop_max.as_secs_f64() * 1e3, frames);
            (frames, loop_sum, loop_max) = (0, Duration::ZERO, Duration::ZERO);
            next_report += Duration::from_secs(1);
        }
        next_frame += period;
        let now = Instant::now();
        if next_frame > now {
            std::thread::sleep(next_frame - now);
        } else {
            next_frame = now;
        }
    }

    // Leave cleanly at the end of the run, and record the clients
    slots
        .iter_mut()
        .filter_map(|slot| slot.client.as_mut())
        .for_each(Virtual::disconnect);
    (0..8).for_each(|_| {
        slots
            .iter_mut()
            .filter_map(|slot| slot.client.as_mut())
            .for_each(|client| client.app.update());
        std::thread::sleep(period);
    });
    slots
        .iter_mut()
        .filter_map(|slot| slot.client.take())
        .for_each(|mut client| {
            client.end = "running";
            loadgen.finish(&client);
        });
    loadgen.write_totals(&slots, 0.0, 0.0, 0);
    println!(
        "loadgen {}: done, {} connects, {} drops, {} clean leaves, {} stale drops, {} stale misses, {} timeouts",
        loadgen.args.label,
        loadgen.totals.connects,
        loadgen.totals.drops,
        loadgen.totals.clean_leaves,
        loadgen.totals.stale_drops,
        loadgen.totals.stale_missed,
        loadgen.totals.timeouts
    );
}
