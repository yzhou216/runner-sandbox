// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

//! Server benchmark, kept in the runner sandbox and never committed to the
//! course repository.
//!
//! The microbenchmark runs `build_app` in a headless app with `MinimalPlugins`
//! and `ServerPlugins`, but without a server entity or any IO, so `Replicate`
//! finds no sender.  Each of N fake clients is a `ClientOf` entity with a
//! `RemoteId` and owns a game like the one that `handle_connected` starts.  A
//! tick triggers `ReceivedInput` for every fourth client and then runs one app
//! update, which runs one fixed step.
//!
//! The end-to-end benchmark runs `ServerPlugin` as the server binary does and
//! connects N in-process lightyear clients to its server entity through
//! crossbeam channels, so it also measures replication.  It times the whole
//! server update, its fixed step, and the `ReplicationSystems::Send` set.  Each
//! client counts the bytes and packets that it receives and the replicated
//! components that change.
//!
//! Both benchmarks start each board with about 105 obstacles in 13 partly
//! filled rows.  Between ticks, they complete rows just below the top of any
//! stack that reaches above row 13, as a piece that locks there would, which
//! makes `delete_full_lines` and `update_score` run regularly and keeps the
//! games from ending.  The rows below stay in place and the top row drops.
//! Only the public API that the server keeps is used: `build_app`,
//! `ServerPlugin`, the helpers in `lib.rs`, and the types in `common`.
//!
//! Run it with
//!
//! ```text
//! cargo test --lib --release --features test -- tests::bench:: --ignored --nocapture --test-threads=1
//! ```
//!
//! and configure it with the `BENCH_*` environment variables that
//! `Settings::from_env` reads.

use std::collections::{HashMap, HashSet};
use std::marker::PhantomData;
use std::net::{IpAddr, Ipv4Addr, SocketAddr};
use std::time::{Duration, Instant};

use bevy::ecs::system::RunSystemOnce;
use bevy::prelude::*;
use bevy::time::TimeUpdateStrategy;
use bevy::time::common_conditions::on_timer;
use common::board::{Block, LockdownTimer, ReceivedInput};
use common::config::{BagType, GameConfig};
use common::data::*;
use common::protocol::*;
use common::{FIXED_TIMESTEP_HZ, HEARTBEAT_INTERVAL};
use lightyear::crossbeam::CrossbeamIo;
use lightyear::link::LinkReceiveSystems;
use lightyear::prelude::client::{ClientPlugins, RawClient};
use lightyear::prelude::server::*;
use lightyear::prelude::*;
use serde_json::{Map, Value, json};

use crate::net::ServerPlugin;
use crate::{build_app, controlled_by, replicate_to};

/// Width of the board
const WIDTH: i32 = BOARD_WIDTH as i32;

/// Rows filled when a game starts
const START_ROWS: i32 = 13;

/// Highest row that a stack may reach between ticks.  A piece that locks in
/// the next tick reaches at most row 17, below the spawn rows 18 and 19.
const MAX_STACK_ROW: i32 = 13;

/// Inputs that the fake players send, with their weights
const INPUT_MIX: [(Input, u64); 6] = [
    (Input::Left, 5),
    (Input::Right, 5),
    (Input::Rotate, 4),
    (Input::Down, 4),
    (Input::Hold, 1),
    (Input::HardDrop, 1),
];

/// Benchmark settings, read from the environment
#[derive(Debug, Clone)]
pub(crate) struct Settings {
    /// Client counts of the microbenchmark (`BENCH_MICRO_CLIENTS`)
    pub(crate) micro_clients: Vec<usize>,
    /// Client counts of the end-to-end benchmark (`BENCH_E2E_CLIENTS`)
    pub(crate) e2e_clients: Vec<usize>,
    /// Repetitions of each measurement (`BENCH_REPS`)
    pub(crate) reps: usize,
    /// Measured ticks in each repetition (`BENCH_TICKS`)
    pub(crate) ticks: usize,
    /// Ticks run before measuring (`BENCH_WARMUP`)
    pub(crate) warmup: usize,
    /// Interval in ticks between the inputs of a client (`BENCH_INPUT_EVERY`)
    pub(crate) input_every: usize,
    /// Replication interval of the end-to-end server in milliseconds
    /// (`BENCH_REPLICATION_MS`).  The server binary runs its loop without a
    /// wait, so with the configured 16 ms it replicates about every 16 ms.  In
    /// the benchmark, each update advances time by a whole tick of 15.625 ms,
    /// so 16 ms would replicate only every second tick; 15 ms replicates every
    /// tick, the closest match.
    pub(crate) replication_ms: u64,
}

impl Settings {
    /// Read the settings from the environment, with defaults for those unset
    pub(crate) fn from_env() -> Self {
        Self {
            micro_clients: env_list("BENCH_MICRO_CLIENTS", &[1, 8, 32, 128]),
            e2e_clients: env_list("BENCH_E2E_CLIENTS", &[1, 8, 32, 64]),
            reps: env_or("BENCH_REPS", 5),
            ticks: env_or("BENCH_TICKS", 2000),
            warmup: env_or("BENCH_WARMUP", 200),
            input_every: env_or("BENCH_INPUT_EVERY", 4).max(1),
            replication_ms: env_or("BENCH_REPLICATION_MS", 15),
        }
    }
}

/// Parse an environment variable, or return the default
fn env_or<T: std::str::FromStr>(name: &str, default: T) -> T {
    std::env::var(name)
        .ok()
        .and_then(|value| value.trim().parse().ok())
        .unwrap_or(default)
}

/// Parse a comma-separated list from an environment variable, or return the
/// default
fn env_list(name: &str, default: &[usize]) -> Vec<usize> {
    std::env::var(name)
        .map(|value| {
            value
                .split(',')
                .filter_map(|item| item.trim().parse().ok())
                .collect()
        })
        .unwrap_or_else(|_| default.to_vec())
}

/// Duration of one server tick, which is also the duration of each app update
pub(crate) fn tick_duration() -> Duration {
    Duration::from_secs_f64(1.0 / FIXED_TIMESTEP_HZ)
}

/// Seed of a repetition, the same for every snapshot
pub(crate) fn seed(clients: usize, rep: usize) -> u64 {
    0x5EED_0000 ^ ((clients as u64) << 16) ^ rep as u64
}

/// Xorshift generator for reproducible inputs and boards
#[derive(Debug, Clone)]
pub(crate) struct XorShift(u64);

impl XorShift {
    /// Create a generator from a seed
    pub(crate) fn new(seed: u64) -> Self {
        Self(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15) | 1)
    }

    /// Next pseudo-random number
    pub(crate) fn next_u64(&mut self) -> u64 {
        let x = self.0 ^ (self.0 << 13);
        let x = x ^ (x >> 7);
        self.0 = x ^ (x << 17);
        self.0
    }

    /// Pseudo-random number below the bound
    pub(crate) fn below(&mut self, bound: u64) -> u64 {
        self.next_u64() % bound
    }
}

/// Pick an input according to `INPUT_MIX`
fn random_input(rng: &mut XorShift) -> Input {
    let roll = rng.below(INPUT_MIX.iter().map(|(_, weight)| weight).sum());
    INPUT_MIX
        .iter()
        .scan(0, |bound, &(input, weight)| {
            *bound += weight;
            Some((input, *bound))
        })
        .find(|&(_, bound)| roll < bound)
        .map_or(Input::Left, |(input, _)| input)
}

/// Duration in microseconds
pub(crate) fn micros(duration: Duration) -> f64 {
    duration.as_secs_f64() * 1e6
}

/// Value at quantile `q` of sorted values
fn quantile(sorted: &[f64], q: f64) -> f64 {
    sorted
        .get(((sorted.len().max(1) - 1) as f64 * q).round() as usize)
        .copied()
        .unwrap_or(0.0)
}

/// Median of the values
pub(crate) fn median(mut values: Vec<f64>) -> f64 {
    values.sort_by(f64::total_cmp);
    quantile(&values, 0.5)
}

/// Mean of the values
fn mean(values: impl Iterator<Item = f64>) -> f64 {
    let (sum, count) = values.fold((0.0, 0usize), |(sum, count), value| {
        (sum + value, count + 1)
    });
    sum / count.max(1) as f64
}

/// Mean, median, 95th percentile and maximum of durations, in microseconds
fn distribution(samples: impl Iterator<Item = Duration>) -> Value {
    let mut us: Vec<f64> = samples.map(micros).collect();
    us.sort_by(f64::total_cmp);
    json!({
        "mean": mean(us.iter().copied()),
        "p50": quantile(&us, 0.5),
        "p95": quantile(&us, 0.95),
        "max": us.last().copied().unwrap_or(0.0),
    })
}

/// Summarize repetitions.  For each timed part, report the median of the
/// repetitions' means with their range, and the medians of their 50th and
/// 95th percentiles.  For each scalar, report the median.
fn summarize(reps: &[Value], parts: &[&str], scalars: &[&str]) -> Value {
    let values = |path: &[&str]| -> Vec<f64> {
        reps.iter()
            .filter_map(|rep| {
                path.iter()
                    .try_fold(rep, |value, key| value.get(*key))
                    .and_then(Value::as_f64)
            })
            .collect()
    };
    let timed = parts.iter().map(|part| {
        let means = values(&[*part, "mean"]);
        (
            part.to_string(),
            json!({
                "mean": median(means.clone()),
                "mean_min": means.iter().copied().fold(f64::INFINITY, f64::min),
                "mean_max": means.iter().copied().fold(f64::NEG_INFINITY, f64::max),
                "p50": median(values(&[*part, "p50"])),
                "p95": median(values(&[*part, "p95"])),
            }),
        )
    });
    let scalar = scalars
        .iter()
        .map(|key| (key.to_string(), json!(median(values(&[*key])))));
    Value::Object(timed.chain(scalar).collect())
}

/// Count and total time of the `ReceivedInput` events of each kind
#[derive(Default)]
pub(crate) struct InputCosts(HashMap<String, (u64, Duration)>);

impl InputCosts {
    /// Add the cost of one event
    fn record(&mut self, input: Input, cost: Duration) {
        let entry = self.0.entry(format!("{input:?}")).or_default();
        entry.0 += 1;
        entry.1 += cost;
    }

    /// Count and mean cost in microseconds of each kind
    fn to_json(&self) -> Value {
        Value::Object(
            self.0
                .iter()
                .map(|(kind, &(count, total))| {
                    (
                        kind.clone(),
                        json!({"count": count, "mean_us": micros(total) / count.max(1) as f64}),
                    )
                })
                .collect(),
        )
    }
}

/// Median over repetitions of the mean cost of each kind of input event
fn summarize_inputs(reps: &[Value]) -> Value {
    Value::Object(
        INPUT_MIX
            .iter()
            .map(|(input, _)| {
                let kind = format!("{input:?}");
                let means: Vec<f64> = reps
                    .iter()
                    .filter_map(|rep| rep["input_kinds"][&kind]["mean_us"].as_f64())
                    .collect();
                (kind, json!(median(means)))
            })
            .collect::<Map<String, Value>>(),
    )
}

/// Wall time spent in a span of the schedules since it was last taken
#[derive(Resource)]
pub(crate) struct SpanTiming<S: Send + Sync + 'static> {
    started: Option<Instant>,
    elapsed: Duration,
    span: PhantomData<S>,
}

impl<S: Send + Sync + 'static> Default for SpanTiming<S> {
    fn default() -> Self {
        Self {
            started: None,
            elapsed: Duration::ZERO,
            span: PhantomData,
        }
    }
}

impl<S: Send + Sync + 'static> SpanTiming<S> {
    /// Take the time accumulated so far
    fn take(&mut self) -> Duration {
        std::mem::take(&mut self.elapsed)
    }
}

/// Fixed steps, from `FixedFirst` to `FixedLast`
pub(crate) struct FixedSpan;

/// Replication, the `ReplicationSystems::Send` set of `PostUpdate`
pub(crate) struct ReplicationSpan;

/// Note when the span starts
fn span_started<S: Send + Sync + 'static>(mut timing: ResMut<SpanTiming<S>>) {
    timing.started = Some(Instant::now());
}

/// Add the time since the span started
fn span_finished<S: Send + Sync + 'static>(mut timing: ResMut<SpanTiming<S>>) {
    if let Some(started) = timing.started.take() {
        timing.elapsed += started.elapsed();
    }
}

/// Time each fixed step of the app
fn time_fixed_steps(app: &mut App) {
    app.init_resource::<SpanTiming<FixedSpan>>()
        .add_systems(FixedFirst, span_started::<FixedSpan>)
        .add_systems(FixedLast, span_finished::<FixedSpan>);
}

/// Time the replication that the app sends in each update
fn time_replication(app: &mut App) {
    app.init_resource::<SpanTiming<ReplicationSpan>>()
        .add_systems(
            PostUpdate,
            (
                span_started::<ReplicationSpan>.before(ReplicationSystems::Send),
                span_finished::<ReplicationSpan>.after(ReplicationSystems::Send),
            ),
        );
}

/// Take the time that the app spent in the span since it was last taken
fn take_span<S: Send + Sync + 'static>(app: &mut App) -> Duration {
    app.world_mut().resource_mut::<SpanTiming<S>>().take()
}

/// Clients that have a game, which are the owners of the shared game states
fn game_owners(world: &mut World) -> Vec<Entity> {
    world
        .query_filtered::<&ControlledBy, With<SharedGameState>>()
        .iter(world)
        .map(|owner| owner.owner)
        .collect()
}

/// Number of games still running
fn games_alive(world: &mut World) -> usize {
    world.query::<&SharedGameState>().iter(world).count()
}

/// Lines cleared so far in all games
fn lines_cleared(world: &mut World) -> u64 {
    world
        .query::<&SharedGameState>()
        .iter(world)
        .map(|state| u64::from(state.lines_cleared))
        .sum()
}

/// Cells of a starting board: `START_ROWS` rows with one or two holes each
fn starting_board(rng: &mut XorShift) -> Vec<Cell> {
    (0..START_ROWS)
        .flat_map(|row| {
            let first = rng.below(WIDTH as u64) as i32;
            let second = rng.below(WIDTH as u64) as i32;
            (0..WIDTH)
                .filter(move |&x| x != first && x != second)
                .map(move |x| Cell(x, row))
        })
        .collect()
}

/// Spawn obstacles on the boards of the given clients, as
/// `deactivate_if_stuck` does
fn spawn_obstacles(
    In(cells): In<Vec<(Entity, Cell)>>,
    peer_ids: Query<&RemoteId, With<ClientOf>>,
    mut commands: Commands,
) {
    cells.into_iter().for_each(|(client, cell)| {
        commands.spawn((
            Block {
                cell,
                color: Color::WHITE,
            },
            Obstacle,
            controlled_by(client),
            replicate_to(client, &peer_ids),
        ));
    });
}

/// Fill the board of every game with a starting board
fn populate_boards(world: &mut World, rng: &mut XorShift) {
    let cells: Vec<(Entity, Cell)> = game_owners(world)
        .into_iter()
        .flat_map(|client| {
            starting_board(rng)
                .into_iter()
                .map(move |cell| (client, cell))
        })
        .collect();
    world
        .run_system_once_with(spawn_obstacles, cells)
        .expect("spawning the starting boards failed");
}

/// Complete the rows just below the top row of every board whose stack
/// reaches above `MAX_STACK_ROW`, skipping the rows that hold a cell of the
/// active piece.
///
/// `delete_full_lines` deletes the completed rows in the next fixed step.
/// Return the number of obstacles on all boards before the completion.
fn maintain_boards(world: &mut World) -> usize {
    let boards = world
        .query_filtered::<(&Block, &ControlledBy), With<Obstacle>>()
        .iter(world)
        .fold(
            HashMap::<Entity, HashSet<Cell>>::new(),
            |mut boards, (block, owner)| {
                boards.entry(owner.owner).or_default().insert(block.cell);
                boards
            },
        );
    let active_rows: HashMap<Entity, HashSet<i32>> = world
        .query_filtered::<(&Tetromino, &ControlledBy), With<Active>>()
        .iter(world)
        .map(|(tetromino, owner)| {
            (
                owner.owner,
                tetromino.cells().iter().map(|cell| cell.1).collect(),
            )
        })
        .collect();
    let fills: Vec<(Entity, Cell)> = boards
        .iter()
        .flat_map(|(&client, cells)| {
            let top = cells.iter().map(|cell| cell.1).max().unwrap_or(-1);
            let blocked = active_rows.get(&client);
            (0..top)
                .rev()
                .filter(move |row| blocked.is_none_or(|rows| !rows.contains(row)))
                .take((top - MAX_STACK_ROW).max(0) as usize)
                .flat_map(|row| (0..WIDTH).map(move |x| Cell(x, row)))
                .filter(move |cell| !cells.contains(cell))
                .map(move |cell| (client, cell))
        })
        .collect();
    let obstacles: usize = boards.values().map(HashSet::len).sum();
    if !fills.is_empty() {
        world
            .run_system_once_with(spawn_obstacles, fills)
            .expect("completing rows failed");
    }
    obstacles
}

/// Build the microbenchmark app: the game logic of the server, with
/// `ServerPlugins` so that `Replicate` works, but without a server entity or IO
fn micro_app() -> App {
    let mut app = App::new();
    app.add_plugins(MinimalPlugins)
        .add_plugins(ServerPlugins {
            tick_duration: tick_duration(),
        })
        .insert_resource(GameConfig {
            bag: BagType::Deterministic,
            ..default()
        })
        .add_plugins(ProtocolPlugin)
        .insert_resource(TimeUpdateStrategy::ManualDuration(tick_duration()));
    build_app(&mut app);
    time_fixed_steps(&mut app);
    app
}

/// Spawn the game state of every client, as `handle_connected` does
fn start_games(
    clients: Query<Entity, With<ClientOf>>,
    peer_ids: Query<&RemoteId, With<ClientOf>>,
    cfg: Res<GameConfig>,
    mut commands: Commands,
) {
    clients.iter().for_each(|client| {
        commands.spawn((
            cfg.build_shared_game_state(),
            cfg.build_private_game_state(),
            LockdownTimer(None),
            controlled_by(client),
            replicate_to(client, &peer_ids),
        ));
    });
}

/// Spawn fake clients and start a game for each of them
fn start_fake_games(world: &mut World, count: usize) -> Vec<Entity> {
    let clients: Vec<Entity> = (0..count)
        .map(|index| {
            world
                .spawn((ClientOf, RemoteId(PeerId::Netcode(index as u64))))
                .id()
        })
        .collect();
    world
        .run_system_once(start_games)
        .expect("starting the games failed");
    clients
}

/// Timing of one microbenchmark tick
#[derive(Debug, Clone, Copy)]
pub(crate) struct TickSample {
    /// Input events and the app update
    pub(crate) total: Duration,
    /// Input events, whose observers run immediately
    pub(crate) inputs: Duration,
    /// App update, which runs one fixed step
    pub(crate) update: Duration,
    /// Fixed step, from `FixedFirst` to `FixedLast`
    pub(crate) fixed: Duration,
    /// Input events triggered
    pub(crate) input_events: usize,
    /// Obstacles on all boards
    pub(crate) obstacles: usize,
}

/// Microbenchmark in progress
pub(crate) struct MicroRun {
    app: App,
    clients: Vec<Entity>,
    rng: XorShift,
    input_every: usize,
    tick: usize,
}

impl MicroRun {
    /// Start a game with a starting board for each of `clients` fake clients.
    /// `setup` may add systems to the app before it is finished.
    pub(crate) fn new(
        clients: usize,
        settings: &Settings,
        seed: u64,
        setup: impl FnOnce(&mut App),
    ) -> Self {
        let mut app = micro_app();
        setup(&mut app);
        app.finish();
        app.cleanup();
        let mut rng = XorShift::new(seed);
        let clients = start_fake_games(app.world_mut(), clients);
        populate_boards(app.world_mut(), &mut rng);
        Self {
            app,
            clients,
            rng,
            input_every: settings.input_every,
            tick: 0,
        }
    }

    /// App of this run
    pub(crate) fn app_mut(&mut self) -> &mut App {
        &mut self.app
    }

    /// Run one tick: keep the boards in range, trigger the inputs due in this
    /// tick, and update the app once.  Only the last two are timed.
    pub(crate) fn tick(&mut self, costs: &mut InputCosts) -> TickSample {
        let obstacles = maintain_boards(self.app.world_mut());
        let tick = self.tick;
        self.tick += 1;
        let input_every = self.input_every;
        let rng = &mut self.rng;
        let events: Vec<(Input, ReceivedInput)> = self
            .clients
            .iter()
            .enumerate()
            .filter(|(index, _)| (tick + index) % input_every == 0)
            .map(|(_, &client)| {
                let input = random_input(rng);
                let event = ReceivedInput {
                    inputs: Inputs(HashSet::from([input])),
                    target: client,
                };
                (input, event)
            })
            .collect();
        let input_events = events.len();
        let world = self.app.world_mut();
        let start = Instant::now();
        let event_costs: Vec<(Input, Duration)> = events
            .into_iter()
            .map(|(input, event)| {
                let begin = Instant::now();
                world.trigger(event);
                (input, begin.elapsed())
            })
            .collect();
        let inputs_done = Instant::now();
        self.app.update();
        let end = Instant::now();
        let fixed = take_span::<FixedSpan>(&mut self.app);
        event_costs
            .into_iter()
            .for_each(|(input, cost)| costs.record(input, cost));
        TickSample {
            total: end - start,
            inputs: inputs_done - start,
            update: end - inputs_done,
            fixed,
            input_events,
            obstacles,
        }
    }
}

/// Run one repetition of the microbenchmark
fn micro_rep(clients: usize, settings: &Settings, seed: u64) -> Value {
    let mut run = MicroRun::new(clients, settings, seed, |_| {});
    let mut warmup_costs = InputCosts::default();
    (0..settings.warmup).for_each(|_| {
        run.tick(&mut warmup_costs);
    });
    let lines_before = lines_cleared(run.app_mut().world_mut());
    let mut costs = InputCosts::default();
    let samples: Vec<TickSample> = (0..settings.ticks).map(|_| run.tick(&mut costs)).collect();
    let lines = lines_cleared(run.app_mut().world_mut()).saturating_sub(lines_before);
    let seconds = settings.ticks as f64 * tick_duration().as_secs_f64();
    json!({
        "total": distribution(samples.iter().map(|sample| sample.total)),
        "inputs": distribution(samples.iter().map(|sample| sample.inputs)),
        "update": distribution(samples.iter().map(|sample| sample.update)),
        "fixed": distribution(samples.iter().map(|sample| sample.fixed)),
        "input_events_per_tick": mean(samples.iter().map(|sample| sample.input_events as f64)),
        "obstacles_per_client":
            mean(samples.iter().map(|sample| sample.obstacles as f64)) / clients as f64,
        "lines_per_client_per_s": lines as f64 / clients as f64 / seconds,
        "games_alive": games_alive(run.app_mut().world_mut()),
        "input_kinds": costs.to_json(),
    })
}

/// Run the microbenchmark with the given number of clients
fn micro_bench(clients: usize, settings: &Settings) -> Value {
    let reps: Vec<Value> = (0..settings.reps)
        .map(|rep| {
            let result = micro_rep(clients, settings, seed(clients, rep));
            eprintln!(
                "micro N={clients} rep {rep}: {:.1} us per tick, fixed step {:.1} us",
                result["total"]["mean"].as_f64().unwrap_or(f64::NAN),
                result["fixed"]["mean"].as_f64().unwrap_or(f64::NAN),
            );
            result
        })
        .collect();
    json!({
        "clients": clients,
        "summary": summarize(
            &reps,
            &["total", "inputs", "update", "fixed"],
            &["input_events_per_tick", "obstacles_per_client", "lines_per_client_per_s", "games_alive"],
        ),
        "input_us": summarize_inputs(&reps),
        "reps": reps,
    })
}

/// IO of an end-to-end client
#[derive(Resource)]
struct ClientIo(CrossbeamIo);

/// Input schedule of an end-to-end client
#[derive(Resource)]
struct ClientDriver {
    index: usize,
    input_every: usize,
    frame: usize,
    active: bool,
    rng: XorShift,
}

/// Traffic that an end-to-end client receives
#[derive(Resource, Default, Debug, Clone, Copy)]
struct ClientStats {
    bytes: u64,
    packets: u64,
    state_updates: u64,
    piece_updates: u64,
    block_updates: u64,
}

impl ClientStats {
    /// Sum of two counts
    fn plus(self, other: Self) -> Self {
        Self {
            bytes: self.bytes + other.bytes,
            packets: self.packets + other.packets,
            state_updates: self.state_updates + other.state_updates,
            piece_updates: self.piece_updates + other.piece_updates,
            block_updates: self.block_updates + other.block_updates,
        }
    }
}

/// Spawn the client entity and connect it, as `tests/net.rs` does
fn spawn_bench_client(mut commands: Commands, io: Res<ClientIo>) {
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

/// Mark the client as connected once its link is up, as `tests/net.rs` does
fn on_bench_client_linked(trigger: On<Add, Linked>, mut commands: Commands) {
    commands
        .entity(trigger.entity)
        .insert((Connected, RemoteId(PeerId::Server)));
}

/// Send one input every `input_every` frames once the driver is active
fn send_bench_input(
    mut driver: ResMut<ClientDriver>,
    mut senders: Query<&mut MessageSender<Inputs>, (With<Client>, With<Connected>)>,
) {
    let driver = &mut *driver;
    driver.frame += 1;
    if !driver.active || (driver.frame + driver.index) % driver.input_every != 0 {
        return;
    }
    let inputs = Inputs(HashSet::from([random_input(&mut driver.rng)]));
    senders
        .iter_mut()
        .for_each(|mut sender| sender.send::<InputChannel>(inputs.clone()));
}

/// Send a heartbeat so that the server keeps the client
fn send_bench_heartbeat(
    mut senders: Query<&mut MessageSender<Heartbeat>, (With<Client>, With<Connected>)>,
) {
    senders
        .iter_mut()
        .for_each(|mut sender| sender.send::<Heartbeat>(Heartbeat));
}

/// Count the packets that arrived on the link before the transport reads them
fn count_received(mut links: Query<&mut Link, With<Client>>, mut stats: ResMut<ClientStats>) {
    links.iter_mut().for_each(|mut link| {
        let payloads: Vec<_> = std::iter::from_fn(|| link.recv.pop()).collect();
        stats.packets += payloads.len() as u64;
        stats.bytes += payloads
            .iter()
            .map(|payload| payload.len() as u64)
            .sum::<u64>();
        payloads
            .into_iter()
            .for_each(|payload| link.recv.push_raw(payload));
    });
}

/// Count the replicated components that changed in this frame
fn count_replicated(
    states: Query<(), Changed<SharedGameState>>,
    pieces: Query<(), Changed<Tetromino>>,
    blocks: Query<(), Changed<Block>>,
    mut stats: ResMut<ClientStats>,
) {
    stats.state_updates += states.iter().count() as u64;
    stats.piece_updates += pieces.iter().count() as u64;
    stats.block_updates += blocks.iter().count() as u64;
}

/// Build an in-process client like the one in `tests/net.rs`, which sends an
/// input every `input_every` frames once its driver is active and counts what
/// it receives
fn bench_client(io: CrossbeamIo, index: usize, input_every: usize, seed: u64) -> App {
    let mut app = App::new();
    app.add_plugins(ClientPlugins {
        tick_duration: tick_duration(),
    })
    .insert_resource(TimeUpdateStrategy::ManualDuration(tick_duration()))
    .add_plugins(ProtocolPlugin)
    .insert_resource(ClientIo(io))
    .insert_resource(ClientDriver {
        index,
        input_every,
        frame: 0,
        active: false,
        rng: XorShift::new(seed ^ ((index as u64 + 1) << 32)),
    })
    .init_resource::<ClientStats>()
    .add_systems(Startup, spawn_bench_client)
    .add_systems(
        PreUpdate,
        count_received
            .in_set(LinkSystems::Receive)
            .after(LinkReceiveSystems::ApplyConditioner),
    )
    .add_systems(
        Update,
        (
            send_bench_input,
            send_bench_heartbeat.run_if(on_timer(HEARTBEAT_INTERVAL)),
            count_replicated,
        ),
    )
    .add_observer(on_bench_client_linked);
    app.finish();
    app.cleanup();
    app
}

/// Build the end-to-end server app as the server binary does, with the
/// WebSocket server on a port that the system picks
fn e2e_server(settings: &Settings) -> App {
    let mut app = App::new();
    app.add_plugins(MinimalPlugins)
        .add_plugins(ServerPlugins {
            tick_duration: tick_duration(),
        })
        .insert_resource(GameConfig {
            bag: BagType::Deterministic,
            server_port: 0,
            replication_interval_ms: settings.replication_ms,
            ..default()
        })
        .add_plugins(ProtocolPlugin)
        .add_plugins(ServerPlugin)
        .insert_resource(TimeUpdateStrategy::ManualDuration(tick_duration()));
    time_fixed_steps(&mut app);
    time_replication(&mut app);
    app.finish();
    app.cleanup();
    app
}

/// Update the server until its server entity has started, and return it
fn wait_for_server(app: &mut App) -> Entity {
    (0..5000)
        .find_map(|_| {
            app.update();
            let world = app.world_mut();
            let started = world
                .query_filtered::<Entity, (With<Server>, With<Started>)>()
                .iter(world)
                .next();
            if started.is_none() {
                std::thread::sleep(Duration::from_millis(1));
            }
            started
        })
        .expect("the server did not start")
}

/// Link a new in-process client to the server entity, as the WebSocket server
/// does for a new session, and return the client app
fn connect_client(
    server: &mut App,
    server_entity: Entity,
    index: usize,
    settings: &Settings,
    seed: u64,
) -> App {
    let (client_io, server_io) = CrossbeamIo::new_pair();
    let address = SocketAddr::new(IpAddr::V4(Ipv4Addr::LOCALHOST), 20_000 + index as u16);
    let world = server.world_mut();
    let link = world
        .spawn((
            LinkOf {
                server: server_entity,
            },
            Link::new(None),
            PeerAddr(address),
            server_io,
        ))
        .id();
    world.trigger(Start { entity: link });
    bench_client(client_io, index, settings.input_every, seed)
}

/// Whether the server runs a game with a piece for every client and every
/// client has received its game state
fn games_ready(server: &mut App, clients: &mut [App]) -> bool {
    let world = server.world_mut();
    let states = world.query::<&SharedGameState>().iter(world).count();
    let pieces = world
        .query_filtered::<(), With<Active>>()
        .iter(world)
        .count();
    states == clients.len()
        && pieces == clients.len()
        && clients.iter_mut().all(|client| {
            let world = client.world_mut();
            world.query::<&SharedGameState>().iter(world).count() == 1
        })
}

/// Timing of one end-to-end tick
#[derive(Debug, Clone, Copy)]
struct ServerSample {
    /// Server update
    update: Duration,
    /// Fixed step of the server update
    fixed: Duration,
    /// Replication in the server update
    replication: Duration,
    /// Obstacles on all boards
    obstacles: usize,
}

/// Update every client, keep the boards in range, then update the server.
/// Only the server update is timed.
fn e2e_step(server: &mut App, clients: &mut [App]) -> ServerSample {
    clients.iter_mut().for_each(|client| client.update());
    let obstacles = maintain_boards(server.world_mut());
    let start = Instant::now();
    server.update();
    let update = start.elapsed();
    ServerSample {
        update,
        fixed: take_span::<FixedSpan>(server),
        replication: take_span::<ReplicationSpan>(server),
        obstacles,
    }
}

/// Run one repetition of the end-to-end benchmark
fn e2e_rep(count: usize, settings: &Settings, seed: u64) -> Value {
    let mut rng = XorShift::new(seed);
    let mut server = e2e_server(settings);
    let server_entity = wait_for_server(&mut server);
    let mut clients: Vec<App> = (0..count)
        .map(|index| connect_client(&mut server, server_entity, index, settings, seed))
        .collect();
    let ready = (0..600).any(|_| {
        e2e_step(&mut server, &mut clients);
        games_ready(&mut server, &mut clients)
    });
    assert!(ready, "the clients did not all receive a game");
    populate_boards(server.world_mut(), &mut rng);
    clients.iter_mut().for_each(|client| {
        client.world_mut().resource_mut::<ClientDriver>().active = true;
    });
    (0..settings.warmup).for_each(|_| {
        e2e_step(&mut server, &mut clients);
    });
    clients.iter_mut().for_each(|client| {
        *client.world_mut().resource_mut::<ClientStats>() = ClientStats::default();
    });
    let lines_before = lines_cleared(server.world_mut());
    let samples: Vec<ServerSample> = (0..settings.ticks)
        .map(|_| e2e_step(&mut server, &mut clients))
        .collect();
    let lines = lines_cleared(server.world_mut()).saturating_sub(lines_before);
    let stats = clients
        .iter()
        .map(|client| *client.world().resource::<ClientStats>())
        .fold(ClientStats::default(), ClientStats::plus);
    let seconds = settings.ticks as f64 * tick_duration().as_secs_f64();
    let per_client_second = |total: u64| total as f64 / count as f64 / seconds;
    let obstacles_per_client =
        mean(samples.iter().map(|sample| sample.obstacles as f64)) / count as f64;
    json!({
        "server": distribution(samples.iter().map(|sample| sample.update)),
        "fixed": distribution(samples.iter().map(|sample| sample.fixed)),
        "replication": distribution(samples.iter().map(|sample| sample.replication)),
        "obstacles_per_client": obstacles_per_client,
        "bytes_per_client_s": per_client_second(stats.bytes),
        "packets_per_client_s": per_client_second(stats.packets),
        "state_updates_per_client_s": per_client_second(stats.state_updates),
        "piece_updates_per_client_s": per_client_second(stats.piece_updates),
        "block_updates_per_client_s": per_client_second(stats.block_updates),
        "lines_per_client_per_s": per_client_second(lines),
        "games_alive": games_alive(server.world_mut()),
    })
}

/// Run the end-to-end benchmark with the given number of clients
fn e2e_bench(count: usize, settings: &Settings) -> Value {
    let reps: Vec<Value> = (0..settings.reps)
        .map(|rep| {
            let result = e2e_rep(count, settings, seed(count, rep));
            eprintln!(
                "e2e N={count} rep {rep}: server {:.1} us per tick, replication {:.1} us, {:.0} bytes per client per s, {:.1} state updates per client per s",
                result["server"]["mean"].as_f64().unwrap_or(f64::NAN),
                result["replication"]["mean"].as_f64().unwrap_or(f64::NAN),
                result["bytes_per_client_s"].as_f64().unwrap_or(f64::NAN),
                result["state_updates_per_client_s"].as_f64().unwrap_or(f64::NAN),
            );
            result
        })
        .collect();
    json!({
        "clients": count,
        "summary": summarize(
            &reps,
            &["server", "fixed", "replication"],
            &[
                "obstacles_per_client",
                "bytes_per_client_s",
                "packets_per_client_s",
                "state_updates_per_client_s",
                "piece_updates_per_client_s",
                "block_updates_per_client_s",
                "lines_per_client_per_s",
                "games_alive",
            ],
        ),
        "reps": reps,
    })
}

/// Print errors from Bevy and lightyear, which have no subscriber without
/// `LogPlugin`
pub(crate) fn init_logging() {
    let _ = bevy::log::tracing_subscriber::fmt()
        .with_max_level(bevy::log::Level::ERROR)
        .with_writer(std::io::stderr)
        .try_init();
}

/// Fail unless the test binary was built from the snapshot that
/// `BENCH_SNAPSHOT` names.  Snapshots that share a target directory build their
/// crates to the same paths, so a stale binary of another snapshot could
/// otherwise run under this name.
pub(crate) fn check_snapshot() {
    let manifest_dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
    if let Ok(snapshot) = std::env::var("BENCH_SNAPSHOT") {
        assert!(
            snapshot.is_empty() || manifest_dir.ends_with(format!("{snapshot}/server")),
            "the test binary was built from {} rather than snapshot {snapshot}",
            manifest_dir.display(),
        );
    }
}

/// Description of the run: the snapshot, the build profile, the machine, and
/// the settings.  A run that measures the baseline on the same runner as
/// another snapshot names that snapshot in `reference_for`.
pub(crate) fn meta(settings: &Settings) -> Value {
    let cpu = std::fs::read_to_string("/proc/cpuinfo")
        .ok()
        .and_then(|info| {
            info.lines()
                .find(|line| line.starts_with("model name"))
                .and_then(|line| line.split(':').nth(1))
                .map(|name| name.trim().to_string())
        })
        .unwrap_or_default();
    let reference_for = std::env::var("BENCH_REFERENCE_FOR")
        .ok()
        .filter(|name| !name.is_empty());
    json!({
        "snapshot": std::env::var("BENCH_SNAPSHOT").unwrap_or_default(),
        "reference_for": reference_for,
        "manifest_dir": env!("CARGO_MANIFEST_DIR"),
        "profile": if cfg!(debug_assertions) { "dev" } else { "release" },
        "cpu": cpu,
        "threads": std::thread::available_parallelism().map(usize::from).unwrap_or(0),
        "reps": settings.reps,
        "ticks": settings.ticks,
        "warmup": settings.warmup,
        "input_every": settings.input_every,
        "replication_ms": settings.replication_ms,
        "tick_us": micros(tick_duration()),
    })
}

/// Print the results and write them to the file named by the environment
/// variable, if it is set
pub(crate) fn write_json(variable: &str, value: &Value) {
    let text = serde_json::to_string_pretty(value).expect("the results serialize");
    println!("{text}");
    if let Ok(path) = std::env::var(variable) {
        std::fs::write(path, text + "\n").expect("writing the results failed");
    }
}

#[test]
#[ignore = "benchmark; run it explicitly with --ignored"]
fn server_bench() {
    check_snapshot();
    init_logging();
    let settings = Settings::from_env();
    eprintln!("{settings:?}");
    let micro: Vec<Value> = settings
        .micro_clients
        .iter()
        .map(|&clients| micro_bench(clients, &settings))
        .collect();
    let e2e: Vec<Value> = settings
        .e2e_clients
        .iter()
        .map(|&count| e2e_bench(count, &settings))
        .collect();
    write_json(
        "BENCH_OUT",
        &json!({"kind": "bench", "meta": meta(&settings), "micro": micro, "e2e": e2e}),
    );
}
