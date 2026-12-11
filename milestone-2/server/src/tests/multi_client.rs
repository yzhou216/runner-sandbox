//! Tests that connect several clients to one server.
//!
//! The provided tests connect a single client.  These tests run one server app
//! and several client apps in one thread, and link each client to the server by
//! its own pair of crossbeam channels, as the provided harness does for one
//! client.  They check that each client gets its own game, replicated only to
//! that client, and that inputs, line clears, bag draws, game over, and leaving
//! affect only the client they belong to.  One more test runs the server past
//! the point where lightyear's tick wraps around, which must not disconnect the
//! clients.  Another sends hold and end game in one input, under both orders of
//! the observers that handle them, which must end the game without a crash.
//! Every update advances time by a fixed amount, so the tests are
//! deterministic.
// From: Claude Code (AI-generated)

use std::any::{type_name, type_name_of_val};
use std::collections::HashSet;
use std::net::{Ipv4Addr, SocketAddr};
use std::time::Duration;

use bevy::ecs::observer::Observer;
use bevy::ecs::query::QueryFilter;
use bevy::ecs::system::RunSystemOnce;
use bevy::prelude::*;
use bevy::time::TimeUpdateStrategy;
use bevy::time::common_conditions::on_timer;
use common::board::{
    Block, GameOver, LOCKDOWN_DURATION, LockdownTimer, ReceivedInput, game_over_on_esc,
};
use common::config::{BagType, GameConfig};
use common::data::*;
use common::protocol::*;
use common::*;
use lightyear::crossbeam::*;
use lightyear::prelude::client::RawClient;
use lightyear::prelude::server::*;
use lightyear::prelude::*;

use crate::game_logic::swap_hold;
use crate::net::*;
use crate::{controlled_by, replicate_to};

/// Duration of one fixed step, which is also the duration of a normal frame.
const FRAME: Duration = Duration::from_nanos((1e9 / FIXED_TIMESTEP_HZ) as u64);

/// Number of frames that the clients get to receive their games.
const CONNECT_FRAMES: usize = 30;

/// Number of frames that a message or an update gets to reach the other side.
const SYNC_FRAMES: usize = 10;

/// Number of frames that a piece resting on something gets to lock.
const LOCK_FRAMES: usize = frames(LOCKDOWN_DURATION) + SYNC_FRAMES;

/// Number of fixed steps after which lightyear's 16-bit tick wraps around.
const TICK_WRAP: u32 = 1 << 16;

/// Number of observer shifts that a test tries.
///
/// Bevy keeps the observers of an event in a hash table, runs them in the
/// order of their slots, and puts each observer in a slot that its entity ID
/// picks.  Shifting the IDs of the game's observers through this many values
/// therefore runs any two observers of one event in both orders, as long as
/// their table has at most this many slots.
const OBSERVER_SHIFTS: usize = 16;

/// Return the number of normal frames that cover the given duration.
const fn frames(duration: Duration) -> usize {
    duration.as_nanos().div_ceil(FRAME.as_nanos()) as usize
}

/// Server ends of the crossbeam channels, one for each client.
///
/// The server keeps these for the whole test, so that a client's channels stay
/// open after the server despawns its link.
#[derive(Resource)]
struct ServerIos(Vec<CrossbeamIo>);

/// Link entities on the server, in the order of the clients.
#[derive(Resource)]
struct Links(Vec<Entity>);

/// Targets of the game over events, in the order that the events happened.
#[derive(Resource, Default)]
struct GameOvers(Vec<Entity>);

/// Client end of a pair of crossbeam channels.
#[derive(Resource)]
struct ClientIo(CrossbeamIo);

/// Inputs that a client sends to the server as soon as it is connected.
#[derive(Resource, Default)]
struct Outbox(Vec<Inputs>);

/// Parts of a game state that the tests compare.
#[derive(Debug, PartialEq, Eq, Clone, Copy)]
struct GameStatus {
    score: u32,
    lines_cleared: u32,
    level: u32,
    hard_drop: bool,
}

impl GameStatus {
    /// The status of a game that has just started.
    const NEW: Self = Self {
        score: 0,
        lines_cleared: 0,
        level: 0,
        hard_drop: false,
    };

    /// Take the compared parts out of the given game state.
    fn of(state: &SharedGameState) -> Self {
        Self {
            score: state.score,
            lines_cleared: state.lines_cleared,
            level: state.level,
            hard_drop: state.hard_drop,
        }
    }
}

/// Build a server for the given client channels, with the same plugins,
/// observers, and systems as the provided harness.
///
/// The server spawns the given number of empty entities before it adds the
/// game's observers.  This shifts the observers' entity IDs, and with them the
/// order in which the observers of one event run.
fn build_server(ios: Vec<CrossbeamIo>, bag: BagType, observer_shift: usize) -> App {
    let mut app = App::new();
    app.add_plugins(bevy::log::LogPlugin::default())
        .add_plugins(ServerPlugins {
            tick_duration: FRAME,
        })
        .insert_resource(GameConfig { bag, ..default() })
        .add_plugins(ProtocolPlugin)
        .insert_resource(ServerIos(ios))
        .init_resource::<GameOvers>()
        .add_systems(Startup, spawn_server)
        .add_observer(handle_new_client)
        .add_observer(handle_connected)
        .add_observer(record_game_over)
        .add_systems(
            Update,
            (
                handle_input,
                handle_heartbeat,
                disconnect_unresponsive_clients.run_if(on_timer(HEARTBEAT_INTERVAL)),
            ),
        )
        .insert_resource(TimeUpdateStrategy::ManualDuration(FRAME));
    (0..observer_shift).for_each(|_| {
        app.world_mut().spawn_empty();
    });
    crate::build_app(&mut app);
    app.finish();
    app.cleanup();
    app
}

/// Spawn the server and a link for each client, and start them all.
///
/// Each link gets its own peer address and so its own remote ID.  Crossbeam
/// links otherwise share one address, and lightyear maps each remote ID to a
/// single link, so every game would be replicated to the same client.
fn spawn_server(mut commands: Commands, ios: Res<ServerIos>) {
    let server = commands.spawn((DeltaManager::default(), RawServer)).id();
    let links: Vec<Entity> = ios
        .0
        .iter()
        .zip(1u16..)
        .map(|(io, port)| {
            commands
                .spawn((
                    Link::new(None),
                    PeerAddr(SocketAddr::new(Ipv4Addr::LOCALHOST.into(), port)),
                    PingManager::new(PingConfig {
                        ping_interval: Duration::default(),
                    }),
                    io.clone(),
                ))
                .insert((LinkOf { server }, ClientOf))
                .id()
        })
        .collect();

    commands.trigger(Start { entity: server });
    // Crossbeam does not turn Linked into Started, as the harness notes
    commands.entity(server).insert(Started);
    links
        .iter()
        .for_each(|&link| commands.trigger(Start { entity: link }));
    commands.insert_resource(Links(links));
}

/// Record the target of every game over event.
fn record_game_over(game_over: On<GameOver>, mut game_overs: ResMut<GameOvers>) {
    game_overs.0.push(game_over.entity);
}

/// Despawn every obstacle on the server, so that idle games never top out.
fn clear_obstacles(obstacles: Query<Entity, With<Obstacle>>, mut commands: Commands) {
    obstacles
        .iter()
        .for_each(|entity| commands.entity(entity).despawn());
}

/// Build a client that connects over the given channels, sends a heartbeat
/// every second, and sends the inputs in its outbox.
fn build_client(io: CrossbeamIo) -> App {
    use lightyear::prelude::client::ClientPlugins;

    let mut app = App::new();
    app.add_plugins(ClientPlugins {
        tick_duration: FRAME,
    })
    .insert_resource(TimeUpdateStrategy::ManualDuration(FRAME))
    .add_plugins(ProtocolPlugin)
    .insert_resource(ClientIo(io))
    .init_resource::<Outbox>()
    .add_systems(Startup, spawn_client)
    .add_systems(
        Update,
        (
            send_heartbeat.run_if(on_timer(HEARTBEAT_INTERVAL)),
            send_inputs,
        ),
    )
    .add_observer(on_client_linked);
    app.finish();
    app.cleanup();
    app
}

/// Spawn the client entity and connect it to the server.
fn spawn_client(mut commands: Commands, io: Res<ClientIo>) {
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

/// Mark the client as connected once its link is up, as the harness does.
fn on_client_linked(trigger: On<Add, Linked>, mut commands: Commands) {
    commands
        .entity(trigger.entity)
        .insert((Connected, RemoteId(PeerId::Server)));
}

/// Send a heartbeat to the server.
fn send_heartbeat(senders: Query<&mut MessageSender<Heartbeat>, (With<Client>, With<Connected>)>) {
    senders
        .into_iter()
        .for_each(|mut sender| sender.send::<Heartbeat>(Heartbeat));
}

/// Send the inputs in the outbox to the server.
fn send_inputs(
    mut outbox: ResMut<Outbox>,
    senders: Query<&mut MessageSender<Inputs>, (With<Client>, With<Connected>)>,
) {
    senders.into_iter().for_each(|mut sender| {
        outbox
            .0
            .drain(..)
            .for_each(|inputs| sender.send::<InputChannel>(inputs));
    });
}

/// One server and several clients, each linked to the server by its own pair
/// of crossbeam channels.
struct MultiRunner {
    server: App,
    clients: Vec<App>,
    /// The link entity of each client on the server.
    links: Vec<Entity>,
    /// The clients that no longer update, like a suspended browser tab.
    frozen: HashSet<usize>,
}

impl MultiRunner {
    /// Connect the given number of clients to a new server that uses the
    /// given type of bag.
    fn new(clients: usize, bag: BagType) -> Self {
        Self::with_observer_shift(clients, bag, 0)
    }

    /// Connect the given number of clients to a new server that uses the
    /// given type of bag and shifts its observers' entity IDs by the given
    /// amount.
    fn with_observer_shift(clients: usize, bag: BagType, observer_shift: usize) -> Self {
        let (client_ios, server_ios): (Vec<_>, Vec<_>) =
            (0..clients).map(|_| CrossbeamIo::new_pair()).unzip();
        let mut runner = Self {
            server: build_server(server_ios, bag, observer_shift),
            clients: client_ios.into_iter().map(build_client).collect(),
            links: Vec::new(),
            frozen: HashSet::new(),
        };
        // First update spawns the server and its links
        runner.step();
        let links = runner.server.world().resource::<Links>().0.clone();
        Self { links, ..runner }
    }

    /// Advance every client that is not frozen, then the server, by one frame.
    fn step(&mut self) {
        let frozen = &self.frozen;
        self.clients
            .iter_mut()
            .enumerate()
            .filter(|(client, _)| !frozen.contains(client))
            .for_each(|(_, app)| app.update());
        self.server.update();
    }

    /// Advance by the given number of frames.
    fn steps(&mut self, frames: usize) {
        (0..frames).for_each(|_| self.step());
    }

    /// Advance until the condition holds, for at most the given number of
    /// frames, and return whether it holds.
    fn step_until(&mut self, max_frames: usize, mut done: impl FnMut(&mut Self) -> bool) -> bool {
        done(self)
            || (0..max_frames).any(|_| {
                self.step();
                done(self)
            })
    }

    /// Advance until every client has received its game state and pieces.
    fn wait_for_games(&mut self) {
        let clients = self.clients.len();
        let ready = self.step_until(CONNECT_FRAMES, |runner| {
            (0..clients).all(|client| {
                runner.client_count::<With<SharedGameState>>(client) > 0
                    && runner.client_count::<With<Active>>(client) > 0
                    && runner.client_count::<With<Next>>(client) > 0
            })
        });
        assert!(
            ready,
            "every client must receive its game within {CONNECT_FRAMES} frames"
        );
    }

    /// Stop updating the given client.
    fn freeze(&mut self, client: usize) {
        self.frozen.insert(client);
    }

    /// Make every app advance time by the given duration on each update.
    fn set_frame_duration(&mut self, frame: Duration) {
        std::iter::once(&mut self.server)
            .chain(self.clients.iter_mut())
            .for_each(|app| {
                app.insert_resource(TimeUpdateStrategy::ManualDuration(frame));
            });
    }

    /// Return the link entity of the given client on the server.
    fn link(&self, client: usize) -> Entity {
        self.links[client]
    }

    /// Return whether the server still has a connected link for the client.
    fn is_linked(&self, client: usize) -> bool {
        self.server
            .world()
            .get_entity(self.link(client))
            .is_ok_and(|link| link.contains::<Connected>())
    }

    /// Return whether the server has recorded a heartbeat time for the client.
    fn has_heartbeat(&self, client: usize) -> bool {
        self.server
            .world()
            .get::<LastReceived>(self.link(client))
            .is_some()
    }

    /// Hand inputs to the client, which sends them to the server over the
    /// network.
    fn send(&mut self, client: usize, inputs: &[Input]) {
        self.clients[client]
            .world_mut()
            .resource_mut::<Outbox>()
            .0
            .push(to_inputs(inputs));
    }

    /// Hand inputs to the server's game logic as if the client had sent them.
    fn trigger(&mut self, client: usize, inputs: &[Input]) {
        let target = self.link(client);
        let world = self.server.world_mut();
        world.trigger(ReceivedInput {
            inputs: to_inputs(inputs),
            target,
        });
        world.flush();
    }

    /// Spawn obstacles for the client on the server, as the game logic does
    /// when a piece locks.
    fn spawn_obstacles(&mut self, client: usize, cells: Vec<Cell>) {
        let owner = self.link(client);
        self.server
            .world_mut()
            .run_system_once(
                move |mut commands: Commands, peer_ids: Query<&RemoteId, With<ClientOf>>| {
                    cells.iter().for_each(|&cell| {
                        commands.spawn((
                            Block {
                                cell,
                                color: Color::WHITE,
                            },
                            Obstacle,
                            controlled_by(owner),
                            replicate_to(owner, &peer_ids),
                        ));
                    });
                },
            )
            .expect("the obstacles must spawn");
    }

    /// Despawn the client's link, as the server does when the client stops
    /// sending heartbeats and when its game ends.
    fn despawn_link(&mut self, client: usize) {
        let link = self.link(client);
        let world = self.server.world_mut();
        assert!(world.despawn(link), "client {client} must have a link");
        world.flush();
    }

    /// Return the targets of the game over events so far.
    fn game_overs(&self) -> Vec<Entity> {
        self.server.world().resource::<GameOvers>().0.clone()
    }

    /// Return the time that the server's fixed steps have covered.
    fn server_fixed_time(&self) -> Duration {
        self.server.world().resource::<Time<Fixed>>().elapsed()
    }

    /// Return whether the server runs `game_over_on_esc` before `swap_hold`
    /// when an input arrives.
    fn esc_runs_before_hold(&self) -> bool {
        let world = self.server.world();
        // Observers of an input, in the order that they run
        let order: Vec<String> = world
            .event_key::<ReceivedInput>()
            .and_then(|key| world.observers().try_get_observers(key))
            .map(|observers| {
                observers
                    .global_observers()
                    .keys()
                    .filter_map(|&observer| world.get::<Observer>(observer))
                    .map(|observer| observer.system_name().to_string())
                    .collect()
            })
            .unwrap_or_default();
        let position = |system: &str| {
            order
                .iter()
                .position(|name| name == system)
                .unwrap_or_else(|| panic!("no input observer is {system}, only {order:?}"))
        };
        position(type_name_of_val(&game_over_on_esc)) < position(type_name_of_val(&swap_hold))
    }

    /// Return the server-side entities whose owner no longer exists.
    fn orphans(&mut self) -> Vec<Entity> {
        let world = self.server.world_mut();
        let mut owned = world.query::<(Entity, &ControlledBy)>();
        let world: &World = world;
        owned
            .iter(world)
            .filter(|(_, control)| world.get_entity(control.owner).is_err())
            .map(|(entity, _)| entity)
            .collect()
    }

    /// Return the server-side entities that pass the filter.
    fn server_count<F: QueryFilter>(&mut self) -> usize {
        let world = self.server.world_mut();
        world.query_filtered::<Entity, F>().iter(world).count()
    }

    /// Return the server-side entities that the client owns and that pass
    /// the filter.
    fn owned<F: QueryFilter>(&mut self, client: usize) -> HashSet<Entity> {
        let owner = self.link(client);
        let world = self.server.world_mut();
        world
            .query_filtered::<(Entity, &ControlledBy), F>()
            .iter(world)
            .filter(|(_, control)| control.owner == owner)
            .map(|(entity, _)| entity)
            .collect()
    }

    /// Return the number of server-side entities with the given component
    /// that the client owns.
    fn owned_count<C: Component>(&mut self, client: usize) -> usize {
        self.owned::<With<C>>(client).len()
    }

    /// Return the numbers of game state, private state, lockdown timer,
    /// active, next, held, and obstacle entities that the client owns on the
    /// server.
    fn owned_kinds(&mut self, client: usize) -> [usize; 7] {
        [
            self.owned_count::<SharedGameState>(client),
            self.owned_count::<PrivateGameState>(client),
            self.owned_count::<LockdownTimer>(client),
            self.owned_count::<Active>(client),
            self.owned_count::<Next>(client),
            self.owned_count::<Hold>(client),
            self.owned_count::<Obstacle>(client),
        ]
    }

    /// Return the given entities that still exist on the server.
    fn survivors(&self, entities: &HashSet<Entity>) -> Vec<Entity> {
        let world = self.server.world();
        entities
            .iter()
            .copied()
            .filter(|&entity| world.get_entity(entity).is_ok())
            .collect()
    }

    /// Return the pieces with the given marker that the client owns on the
    /// server.
    fn server_pieces<M: Component>(&mut self, client: usize) -> Vec<Tetromino> {
        let owned = self.owned::<(With<M>, With<Tetromino>)>(client);
        let world = self.server.world();
        owned
            .iter()
            .filter_map(|&entity| world.get::<Tetromino>(entity).copied())
            .collect()
    }

    /// Return the single piece with the given marker that the client owns on
    /// the server.
    fn server_piece<M: Component>(&mut self, client: usize) -> Tetromino {
        let pieces = self.server_pieces::<M>(client);
        assert_eq!(
            pieces.len(),
            1,
            "client {client} must own exactly one {} piece on the server",
            type_name::<M>()
        );
        pieces[0]
    }

    /// Return the bag positions of the client's active, next, and held pieces
    /// on the server.
    fn lineup(&mut self, client: usize) -> [Option<usize>; 3] {
        [
            self.server_pieces::<Active>(client)
                .first()
                .and_then(bag_index),
            self.server_pieces::<Next>(client)
                .first()
                .and_then(bag_index),
            self.server_pieces::<Hold>(client)
                .first()
                .and_then(bag_index),
        ]
    }

    /// Return the cells of the obstacles that the client owns on the server.
    fn server_obstacles(&mut self, client: usize) -> Vec<Cell> {
        let owned = self.owned::<(With<Obstacle>, With<Block>)>(client);
        let world = self.server.world();
        sorted(
            owned
                .iter()
                .filter_map(|&entity| world.get::<Block>(entity))
                .map(|block| block.cell),
        )
    }

    /// Return the status of the client's game on the server.
    fn server_status(&mut self, client: usize) -> GameStatus {
        let owned = self.owned::<With<SharedGameState>>(client);
        let world = self.server.world();
        let statuses: Vec<GameStatus> = owned
            .iter()
            .filter_map(|&entity| world.get::<SharedGameState>(entity))
            .map(GameStatus::of)
            .collect();
        assert_eq!(
            statuses.len(),
            1,
            "client {client} must own exactly one game state on the server"
        );
        statuses[0]
    }

    /// Return the entities in the client's world that pass the filter.
    fn client_entities<F: QueryFilter>(&mut self, client: usize) -> Vec<Entity> {
        let world = self.clients[client].world_mut();
        world.query_filtered::<Entity, F>().iter(world).collect()
    }

    /// Return the number of entities in the client's world that pass the
    /// filter.
    fn client_count<F: QueryFilter>(&mut self, client: usize) -> usize {
        self.client_entities::<F>(client).len()
    }

    /// Return the pieces with the given marker that the client sees.
    fn client_pieces<M: Component>(&mut self, client: usize) -> Vec<Tetromino> {
        let entities = self.client_entities::<(With<M>, With<Tetromino>)>(client);
        let world = self.clients[client].world();
        entities
            .iter()
            .filter_map(|&entity| world.get::<Tetromino>(entity).copied())
            .collect()
    }

    /// Return the cells of the obstacles that the client sees.
    fn client_obstacles(&mut self, client: usize) -> Vec<Cell> {
        let entities = self.client_entities::<(With<Obstacle>, With<Block>)>(client);
        let world = self.clients[client].world();
        sorted(
            entities
                .iter()
                .filter_map(|&entity| world.get::<Block>(entity))
                .map(|block| block.cell),
        )
    }

    /// Return the statuses of the game states that the client sees.
    fn client_statuses(&mut self, client: usize) -> Vec<GameStatus> {
        let entities = self.client_entities::<With<SharedGameState>>(client);
        let world = self.clients[client].world();
        entities
            .iter()
            .filter_map(|&entity| world.get::<SharedGameState>(entity))
            .map(GameStatus::of)
            .collect()
    }

    /// Return whether the client sees its own game, and nothing else, as the
    /// server has it.
    fn client_in_sync(&mut self, client: usize) -> bool {
        self.client_pieces::<Active>(client) == self.server_pieces::<Active>(client)
            && self.client_pieces::<Next>(client) == self.server_pieces::<Next>(client)
            && self.client_pieces::<Hold>(client) == self.server_pieces::<Hold>(client)
            && self.client_obstacles(client) == self.server_obstacles(client)
            && self.client_statuses(client) == [self.server_status(client)]
    }
}

/// Turn a list of inputs into an input message.
fn to_inputs(inputs: &[Input]) -> Inputs {
    Inputs(inputs.iter().copied().collect())
}

/// Return a copy of the tetromino moved by the given offset.
fn shifted(tetromino: Tetromino, dx: i32, dy: i32) -> Tetromino {
    let mut moved = tetromino;
    moved.shift(dx, dy);
    moved
}

/// Return the position of the tetromino's type in the deterministic bag's
/// order, which the color identifies.
fn bag_index(tetromino: &Tetromino) -> Option<usize> {
    ALL_TETROMINO_TYPES
        .iter()
        .position(|&kind| get_tetromino(kind).color == tetromino.color)
}

/// Return the cells of the given row at the given columns.
fn row(y: i32, columns: impl IntoIterator<Item = i32>) -> Vec<Cell> {
    columns.into_iter().map(|x| Cell(x, y)).collect()
}

/// Collect the cells in order.
fn sorted(cells: impl IntoIterator<Item = Cell>) -> Vec<Cell> {
    let mut cells: Vec<Cell> = cells.into_iter().collect();
    cells.sort();
    cells
}

/// Check that only the given client's game has ended, that the server has
/// dropped the client and every entity that it owned, and that the other
/// client plays on.
fn assert_game_ended_alone(
    runner: &mut MultiRunner,
    ended: usize,
    owned: &HashSet<Entity>,
    playing: usize,
) {
    let game_overs = runner.game_overs();
    let ended_link = runner.link(ended);
    assert!(
        !game_overs.is_empty() && game_overs.iter().all(|&target| target == ended_link),
        "only client {ended} ({ended_link:?}) must get game over, but these did: {game_overs:?}"
    );
    assert!(
        !runner.is_linked(ended),
        "game over must disconnect client {ended}"
    );
    let survivors = runner.survivors(owned);
    assert!(
        survivors.is_empty(),
        "every entity of client {ended} must be gone, but these remain: {survivors:?}"
    );
    assert_eq!(
        [
            runner.server_count::<With<SharedGameState>>(),
            runner.server_count::<With<Tetromino>>(),
            runner.server_count::<With<Block>>(),
        ],
        [1, 2, 0],
        "only the game state, active piece, and next piece of client {playing} must remain"
    );

    assert!(runner.is_linked(playing), "client {playing} must stay");
    assert_eq!(runner.owned_kinds(playing), [1, 1, 1, 1, 1, 0, 0]);
    let before = runner.server_piece::<Active>(playing);
    runner.trigger(playing, &[Input::Left]);
    assert_eq!(
        runner.server_piece::<Active>(playing),
        shifted(before, -1, 0),
        "client {playing} must keep playing"
    );
    assert!(
        runner.step_until(SYNC_FRAMES, |runner| runner.client_in_sync(playing)),
        "client {playing} must keep receiving its game"
    );
}

// From: Claude Code (AI-generated)
#[test]
fn each_client_gets_its_own_game() {
    const CLIENTS: usize = 3;
    let mut runner = MultiRunner::new(CLIENTS, BagType::Deterministic);
    runner.wait_for_games();
    // Time for stray replication to arrive
    runner.steps(SYNC_FRAMES);

    (0..CLIENTS).for_each(|client| {
        assert_eq!(
            runner.owned_kinds(client),
            [1, 1, 1, 1, 1, 0, 0],
            "client {client} must own one game state, private state, lockdown timer, \
             active piece, and next piece on the server"
        );
        assert_eq!(
            [
                runner.client_count::<With<SharedGameState>>(client),
                runner.client_count::<With<Active>>(client),
                runner.client_count::<With<Next>>(client),
                runner.client_count::<With<Hold>>(client),
                runner.client_count::<With<Block>>(client),
            ],
            [1, 1, 1, 0, 0],
            "client {client} must see only its own game state, active piece, and next piece"
        );
    });
    assert_eq!(
        runner.server_count::<With<SharedGameState>>(),
        CLIENTS,
        "the server must run one game for each client"
    );
    assert!(
        runner.step_until(SYNC_FRAMES, |runner| {
            (0..CLIENTS).all(|client| runner.client_in_sync(client))
        }),
        "every client must see its own game as the server has it"
    );
}

// From: Claude Code (AI-generated)
#[test]
fn inputs_move_only_their_clients_piece() {
    const LEFT: usize = 0;
    const RIGHT: usize = 1;
    const IDLE: usize = 2;
    let mut runner = MultiRunner::new(3, BagType::Deterministic);
    runner.wait_for_games();

    // Games that start together have the same piece in the same place
    let idle = runner.server_piece::<Active>(IDLE);
    assert_eq!(runner.server_piece::<Active>(LEFT), idle);
    assert_eq!(runner.server_piece::<Active>(RIGHT), idle);

    // One input over the network and one handed to the game logic
    runner.send(LEFT, &[Input::Left]);
    runner.trigger(RIGHT, &[Input::Right]);

    // Gravity moves all pieces alike, so compare against the idle piece
    let moved_apart = |runner: &mut MultiRunner| {
        let idle = runner.server_piece::<Active>(IDLE);
        runner.server_piece::<Active>(LEFT) == shifted(idle, -1, 0)
            && runner.server_piece::<Active>(RIGHT) == shifted(idle, 1, 0)
    };
    assert!(
        runner.step_until(SYNC_FRAMES, moved_apart),
        "each input must move only the piece of the client it came from"
    );
    runner.steps(SYNC_FRAMES);
    assert!(
        moved_apart(&mut runner),
        "each input must move the piece only once"
    );
    assert!(
        runner.step_until(SYNC_FRAMES, |runner| {
            (0..3).all(|client| runner.client_in_sync(client))
        }),
        "every client must see its own piece where the server has it"
    );
}

// From: Claude Code (AI-generated)
#[test]
fn line_clear_scores_only_for_its_client() {
    const PLAYER: usize = 0;
    const OTHER: usize = 1;
    let mut runner = MultiRunner::new(2, BagType::Deterministic);
    runner.wait_for_games();

    // The first piece is an S, which fills columns 3 and 4 of the bottom row
    // when it drops straight down.  The other client's obstacles fill exactly
    // those two cells, so a server that mixed up the boards would see a full
    // row at once, and would stop the player's S on top of them.
    let player_row = row(0, [0, 1, 2, 5, 6, 7, 8, 9]);
    let other_row = row(0, [3, 4]);
    runner.spawn_obstacles(PLAYER, player_row.clone());
    runner.spawn_obstacles(OTHER, other_row.clone());
    runner.steps(SYNC_FRAMES);
    assert_eq!(runner.server_obstacles(PLAYER), player_row);
    assert_eq!(runner.server_obstacles(OTHER), other_row);

    // Hard drop on, then drop
    runner.send(PLAYER, &[Input::HardDrop]);
    runner.step();
    runner.send(PLAYER, &[Input::Down]);
    assert!(
        runner.step_until(LOCK_FRAMES, |runner| {
            runner.server_status(PLAYER).lines_cleared > 0
        }),
        "the player's piece must lock on the bottom row and clear it"
    );

    // Top half of the S drops into the cleared row
    assert_eq!(runner.server_obstacles(PLAYER), row(0, [4, 5]));
    assert_eq!(
        runner.server_status(PLAYER),
        GameStatus {
            score: 40,
            lines_cleared: 1,
            level: 0,
            hard_drop: true,
        }
    );
    assert_eq!(
        runner.server_obstacles(OTHER),
        other_row,
        "the player's line clear must not touch the other client's obstacles"
    );
    assert_eq!(
        runner.server_status(OTHER),
        GameStatus::NEW,
        "the player's hard drop and line clear must not change the other client's game"
    );
    assert!(
        runner.step_until(SYNC_FRAMES, |runner| {
            (0..2).all(|client| runner.client_in_sync(client))
        }),
        "each client must see its own board and score"
    );
}

// From: Claude Code (AI-generated)
#[test]
fn each_client_draws_from_its_own_bag() {
    const PLAYER: usize = 0;
    const OTHER: usize = 1;
    // Positions in the deterministic bag
    const S: usize = 0;
    const Z: usize = 1;
    const L: usize = 2;
    const J: usize = 3;
    const T: usize = 4;
    const FRESH: [Option<usize>; 3] = [Some(S), Some(Z), None];
    let mut runner = MultiRunner::new(2, BagType::Deterministic);
    runner.wait_for_games();
    assert_eq!(runner.lineup(PLAYER), FRESH);
    assert_eq!(runner.lineup(OTHER), FRESH);

    // Holding the S takes the Z out of the player's bag
    runner.trigger(PLAYER, &[Input::Hold]);
    assert_eq!(runner.lineup(PLAYER), [Some(Z), Some(L), Some(S)]);
    assert_eq!(runner.lineup(OTHER), FRESH);

    // Each hard drop takes the next piece out of the player's bag
    runner.trigger(PLAYER, &[Input::HardDrop]);
    [L, J].into_iter().for_each(|expected| {
        runner.trigger(PLAYER, &[Input::Down]);
        assert!(
            runner.step_until(LOCK_FRAMES, |runner| {
                runner.lineup(PLAYER)[0] == Some(expected)
            }),
            "the player's next piece must come from its own bag"
        );
    });
    assert_eq!(runner.lineup(PLAYER), [Some(J), Some(T), Some(S)]);
    assert_eq!(
        runner.lineup(OTHER),
        FRESH,
        "the player's draws must not advance the other client's bag"
    );

    // Other client's bag gives the same pieces in the same order
    runner.trigger(OTHER, &[Input::Hold]);
    assert_eq!(runner.lineup(OTHER), [Some(Z), Some(L), Some(S)]);
    runner.trigger(OTHER, &[Input::HardDrop]);
    runner.trigger(OTHER, &[Input::Down]);
    assert!(
        runner.step_until(LOCK_FRAMES, |runner| runner.lineup(OTHER)[0] == Some(L)),
        "the other client's next piece must come from its own bag"
    );
    assert_eq!(runner.lineup(OTHER), [Some(L), Some(J), Some(S)]);
    assert_eq!(runner.lineup(PLAYER), [Some(J), Some(T), Some(S)]);
}

// From: Claude Code (AI-generated)
#[test]
fn leaving_client_takes_only_its_own_entities() {
    const LEAVING: usize = 0;
    const STAYING: usize = 1;
    let mut runner = MultiRunner::new(2, BagType::Deterministic);
    runner.wait_for_games();

    // Held piece and obstacles, so that each client owns every kind of entity
    (0..2).for_each(|client| {
        runner.trigger(client, &[Input::Hold]);
        runner.spawn_obstacles(client, row(0, [0, 1, 2]));
    });
    runner.steps(SYNC_FRAMES);
    (0..2).for_each(|client| {
        assert_eq!(
            runner.owned_kinds(client),
            [1, 1, 1, 1, 1, 1, 3],
            "client {client} must own one entity of each kind and three obstacles"
        );
    });
    let leaving = runner.owned::<()>(LEAVING);
    let staying = runner.owned::<()>(STAYING);

    runner.despawn_link(LEAVING);
    runner.step();

    let survivors = runner.survivors(&leaving);
    assert!(
        survivors.is_empty(),
        "every entity of the leaving client must be gone, but these remain: {survivors:?}"
    );
    assert_eq!(
        runner.owned::<()>(STAYING),
        staying,
        "the staying client's entities must be untouched"
    );
    assert_eq!(
        [
            runner.server_count::<With<SharedGameState>>(),
            runner.server_count::<With<Tetromino>>(),
            runner.server_count::<With<Block>>(),
        ],
        [1, 3, 3],
        "only the staying client's game must remain"
    );

    // Staying client plays on
    let before = runner.server_piece::<Active>(STAYING);
    runner.trigger(STAYING, &[Input::Left]);
    assert_eq!(
        runner.server_piece::<Active>(STAYING),
        shifted(before, -1, 0)
    );
    assert!(
        runner.step_until(SYNC_FRAMES, |runner| runner.client_in_sync(STAYING)),
        "the staying client must keep receiving its game"
    );
}

// From: Claude Code (AI-generated)
#[test]
fn only_the_stale_client_is_disconnected() {
    const STALE: usize = 0;
    const LIVE: usize = 1;
    let mut runner = MultiRunner::new(2, BagType::Deterministic);
    runner.wait_for_games();
    // Heartbeats from both clients
    runner.steps(frames(2 * HEARTBEAT_INTERVAL));
    let stale = runner.owned::<()>(STALE);
    let live = runner.owned::<()>(LIVE);

    runner.freeze(STALE);
    assert!(
        runner.step_until(
            frames(DISCONNECT_INTERVAL + 2 * HEARTBEAT_INTERVAL),
            |runner| !runner.is_linked(STALE)
        ),
        "the server must disconnect a client that stopped sending heartbeats"
    );
    runner.step();
    let survivors = runner.survivors(&stale);
    assert!(
        survivors.is_empty(),
        "every entity of the stale client must be gone, but these remain: {survivors:?}"
    );

    // Live client outlasts another full timeout
    runner.steps(frames(DISCONNECT_INTERVAL));
    assert!(
        runner.is_linked(LIVE),
        "the server must keep a client that sends heartbeats"
    );
    assert_eq!(
        runner.owned::<()>(LIVE),
        live,
        "the live client's entities must be untouched"
    );
    assert_eq!(runner.server_count::<With<SharedGameState>>(), 1);
    assert!(
        runner.step_until(SYNC_FRAMES, |runner| runner.client_in_sync(LIVE)),
        "the live client must keep receiving its game"
    );
}

// From: Claude Code (AI-generated)
#[test]
fn game_over_ends_only_its_clients_game() {
    const TOPPED_OUT: usize = 0;
    const PLAYING: usize = 1;
    let mut runner = MultiRunner::new(2, BagType::Deterministic);
    runner.wait_for_games();

    // A tower right under the first piece, with no full row, holds the piece
    // where it spawned.  Once the piece locks, the next one has no room.
    let tower = (0..18).flat_map(|y| row(y, 3..=6)).collect();
    runner.spawn_obstacles(TOPPED_OUT, tower);
    let topped_out = runner.owned::<()>(TOPPED_OUT);
    assert!(
        runner.step_until(LOCK_FRAMES, |runner| !runner.game_overs().is_empty()),
        "a client whose next piece has no room must get game over"
    );
    runner.step();

    assert_game_ended_alone(&mut runner, TOPPED_OUT, &topped_out, PLAYING);
}

// From: Claude Code (AI-generated)
#[test]
fn end_game_input_ends_only_the_senders_game() {
    const QUITTER: usize = 0;
    const PLAYING: usize = 1;
    let mut runner = MultiRunner::new(2, BagType::Deterministic);
    runner.wait_for_games();
    let quitter = runner.owned::<()>(QUITTER);

    runner.send(QUITTER, &[Input::EndGame]);
    assert!(
        runner.step_until(SYNC_FRAMES, |runner| !runner.game_overs().is_empty()),
        "the end game input must end the game"
    );
    runner.step();

    assert_game_ended_alone(&mut runner, QUITTER, &quitter, PLAYING);
}

// From: Claude Code (AI-generated)
#[test]
fn server_survives_tick_wrap() {
    const CLIENTS: usize = 2;
    // Bevy's virtual time advances by at most 250 ms per update
    const LONG_FRAME: Duration = Duration::from_millis(250);
    let mut runner = MultiRunner::new(CLIENTS, BagType::Deterministic);
    runner.wait_for_games();
    assert!(
        runner.step_until(frames(2 * HEARTBEAT_INTERVAL), |runner| {
            (0..CLIENTS).all(|client| runner.has_heartbeat(client))
        }),
        "the server must have a heartbeat time for every client"
    );

    // Idle games would top out long before the tick wraps
    runner.server.add_systems(Last, clear_obstacles);
    // Many fixed steps per update keep the test fast
    runner.set_frame_duration(LONG_FRAME);
    // Past the wrap by more than the disconnect interval
    let target = FRAME * (TICK_WRAP + frames(DISCONNECT_INTERVAL + 2 * HEARTBEAT_INTERVAL) as u32);
    let max_frames = target.as_nanos().div_ceil(LONG_FRAME.as_nanos()) as usize;
    assert!(
        runner.step_until(max_frames, |runner| runner.server_fixed_time() >= target),
        "the server must run {} fixed steps",
        target.as_nanos() / FRAME.as_nanos()
    );

    (0..CLIENTS).for_each(|client| {
        assert!(
            runner.is_linked(client),
            "client {client} must stay connected after the tick wraps"
        );
        assert_eq!(
            runner.owned_count::<SharedGameState>(client),
            1,
            "client {client} must keep its game after the tick wraps"
        );
        assert_eq!(
            runner.client_count::<(With<Client>, With<Connected>)>(client),
            1,
            "client {client} must still be connected after the tick wraps"
        );
    });
}

/// Have the first of two clients send hold and end game in one input, after a
/// first hold if `held` is set, on a server whose observers are shifted by the
/// given amount.  Check that only that client's game ends, and that the server
/// drops the client and every entity that it owned.
///
/// Return whether the server ran `game_over_on_esc` before `swap_hold`.
fn hold_and_end_game(observer_shift: usize, held: bool) -> bool {
    const QUITTER: usize = 0;
    const PLAYING: usize = 1;
    let mut runner = MultiRunner::with_observer_shift(2, BagType::Deterministic, observer_shift);
    let esc_first = runner.esc_runs_before_hold();
    eprintln!(
        "Observer shift {observer_shift}: game_over_on_esc runs {} swap_hold, piece held: {held}",
        if esc_first { "before" } else { "after" }
    );
    runner.wait_for_games();
    if held {
        runner.send(QUITTER, &[Input::Hold]);
        assert!(
            runner.step_until(SYNC_FRAMES, |runner| {
                runner.owned_count::<Hold>(QUITTER) == 1
            }),
            "a hold must put the piece in the hold window"
        );
    }
    let quitter = runner.owned::<()>(QUITTER);

    // Both keys in one message, as when they are pressed in the same frame
    runner.send(QUITTER, &[Input::Hold, Input::EndGame]);
    assert!(
        runner.step_until(SYNC_FRAMES, |runner| !runner.game_overs().is_empty()),
        "the end game input must end the game"
    );
    runner.step();

    let orphans = runner.orphans();
    assert!(
        orphans.is_empty(),
        "no entity may outlive its owner, but these did: {orphans:?}"
    );
    assert_game_ended_alone(&mut runner, QUITTER, &quitter, PLAYING);
    esc_first
}

// From: Claude Code (AI-generated)
#[test]
fn hold_with_end_game_ends_only_the_senders_game() {
    let esc_first: Vec<bool> = (0..OBSERVER_SHIFTS)
        .flat_map(|shift| [false, true].map(|held| hold_and_end_game(shift, held)))
        .collect();
    assert!(
        esc_first.contains(&true) && esc_first.contains(&false),
        "the observer shifts must run game_over_on_esc both before and after swap_hold, \
         but it ran before in these cases: {esc_first:?}"
    );
}
