//! The networking code, the bulk of the server.

use crate::game_logic::{at_spawn_position, in_side_window};
use crate::{controlled_by, replicate_to};
use bevy::prelude::*;
use bevy::time::common_conditions::on_timer;
use common::board::{LockdownTimer, ReceivedInput};
use common::config::GameConfig;
use common::data::{Active, Next};
use common::protocol::*;
use common::*;
use core::net::SocketAddr;
use core::time::Duration;
use lightyear::core::tick::TickDuration;
use lightyear::core::time::TickInstant;
use lightyear::prelude::server::*;
use lightyear::prelude::*;
use std::net::{Ipv4Addr, Ipv6Addr};

/// The last time we received a heartbeat from a client.
#[derive(Component)]
pub struct LastReceived(Duration);

// A helper to convert lightyear ticks to durations.  Not fully necessary.
fn current_time(timeline: &LocalTimeline, tick_duration: &TickDuration) -> Duration {
    TickInstant::from(timeline.tick()).as_duration(**tick_duration)
}

/// Inject the actual game server logic
pub struct ServerPlugin;

impl Plugin for ServerPlugin {
    fn build(&self, app: &mut App) {
        app.add_systems(Startup, startup)
            .add_observer(handle_new_client)
            .add_observer(handle_connected)
            .add_systems(
                Update,
                (
                    handle_input,
                    handle_heartbeat,
                    debug_server.run_if(on_timer(Duration::from_millis(1000))),
                    disconnect_unresponsive_clients.run_if(on_timer(HEARTBEAT_INTERVAL)),
                ),
            );
        crate::build_app(app);
    }
}

/// Spawn the WebSocket server entity and begin listening.
fn startup(mut commands: Commands, cfg: Res<GameConfig>) {
    let server_addr = if cfg.server_addr.is_ipv4() {
        Ipv4Addr::UNSPECIFIED.into()
    } else {
        Ipv6Addr::UNSPECIFIED.into()
    };
    let bind_addr = SocketAddr::new(server_addr, cfg.server_port);
    let ws_config = ServerConfig::builder()
        .with_bind_default(cfg.server_port)
        .with_no_encryption();
    let server = commands
        .spawn((
            RawServer,
            WebSocketServerIo { config: ws_config },
            LocalAddr(bind_addr),
        ))
        .id();
    commands.trigger(Start { entity: server });
    info!("Starting server on {bind_addr}");
}

/// Periodically log the server state
pub fn debug_server(servers: Query<(Entity, &Server)>) {
    for (entity, server) in servers {
        info!("server {:?}: {:?}", entity, server);
    }
}

/// When a new client link is established, enable replication to that client.
pub fn handle_new_client(trigger: On<Add, LinkOf>, mut commands: Commands, cfg: Res<GameConfig>) {
    info!("new client for {:?}", trigger.entity);
    commands
        .entity(trigger.entity)
        .insert(ReplicationSender::new(
            cfg.replication_interval(),
            SendUpdatesMode::SinceLastAck,
            false,
        ));
}

/// When a client is fully connected, start a game for it.
///
/// Each client gets its own game state, active piece and next piece, which are
/// replicated only to that client.  The private state, which holds the bag, and
/// the lockdown timer stay on the server.
pub fn handle_connected(
    trigger: On<Add, Connected>,
    peer_ids: Query<&RemoteId, With<ClientOf>>,
    cfg: Res<GameConfig>,
    mut commands: Commands,
) {
    let client = trigger.entity;
    let client_id = peer_ids
        .get(client)
        .expect("Possible networking stack bug: Client connected with no remote ID!");
    info!("Client {:?} ({:?}) connected", client, client_id);

    let mut private = cfg.build_private_game_state();
    let active = at_spawn_position(private.bag.next_tetromino());
    let next = in_side_window(private.bag.peek());

    commands.spawn((
        cfg.build_shared_game_state(),
        private,
        LockdownTimer(None),
        controlled_by(client),
        replicate_to(client, &peer_ids),
    ));
    commands.spawn((
        active,
        Active,
        controlled_by(client),
        replicate_to(client, &peer_ids),
    ));
    commands.spawn((
        next,
        Next,
        controlled_by(client),
        replicate_to(client, &peer_ids),
    ));
}

/// Drain the input messages from every client and let the game logic handle
/// them for the client that sent them.
pub fn handle_input(
    receivers: Query<(Entity, &mut MessageReceiver<Inputs>)>,
    mut commands: Commands,
) {
    receivers.into_iter().for_each(|(client, mut receiver)| {
        receiver.receive().for_each(|inputs| {
            commands.trigger(ReceivedInput {
                inputs,
                target: client,
            })
        })
    });
}

/// Refresh clients that send a heartbeat signal
pub fn handle_heartbeat(
    receivers: Query<(Entity, &mut MessageReceiver<Heartbeat>)>,
    mut commands: Commands,
    timeline: Res<LocalTimeline>,
    tick_duration: Res<TickDuration>,
) {
    for (client, mut receiver) in receivers {
        if receiver.receive().last().is_some() {
            info!("Heartbeat received from {client:?}");
            commands
                .entity(client)
                .insert(LastReceived(current_time(&timeline, &tick_duration)));
        }
    }
}

/// Disconnect clients that we haven't received a message from in a long time.
/// If the disconnected client controlled the block, transfer control to another
/// alive client, or despawn the block if none remain.
pub fn disconnect_unresponsive_clients(
    clients: Query<(Entity, &LastReceived)>,
    timeline: Res<LocalTimeline>,
    tick_duration: Res<TickDuration>,
    mut commands: Commands,
) {
    let current_time = current_time(&timeline, &tick_duration);

    for (entity, LastReceived(last_received_time)) in &clients {
        if current_time - *last_received_time > DISCONNECT_INTERVAL {
            warn!("{entity:?} has been stale! disconnecting.");
            commands.entity(entity).despawn();
        }
    }
}
