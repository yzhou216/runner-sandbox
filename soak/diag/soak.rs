// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

//! Sandbox-only diagnostics for the soak test, added by `soak/apply.sh`.
//!
//! Once a second, this prints one `SOAK` line to standard output with the
//! number of fixed steps and frames in that second, the longest frame, the
//! lightyear tick, and the counts of clients, sessions, peers, and game
//! entities.  A panic also prints a `SOAK_PANIC` line with the uptime before
//! the usual message.
//!
//! When `SOAK_FRAME_WAIT_US` is set, the server's loop waits for at least that
//! many microseconds per frame instead of running frames back to back, which
//! the soak test uses to show how the memory growth depends on the frame rate.
//! When `SOAK_EXIT_AFTER_S` is set, the server exits normally after that many
//! seconds, so that a heap profiler sees a clean exit.

use bevy::app::ScheduleRunnerPlugin;
use bevy::ecs::relationship::RelationshipTarget;
use bevy::prelude::*;
use common::board::Block;
use common::data::{SharedGameState, Tetromino};
use lightyear::prelude::server::ClientOf;
use lightyear::prelude::{
    Connected, ControlledBy, ControlledByRemote, LocalTimeline, PeerMetadata,
};
use std::sync::OnceLock;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

/// When the diagnostics were installed, close to the server's start
static START: OnceLock<Instant> = OnceLock::new();

/// Seconds since the diagnostics were installed
fn uptime() -> f64 {
    START.get_or_init(Instant::now).elapsed().as_secs_f64()
}

/// Seconds since the Unix epoch
fn wall() -> f64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0.0, |since| since.as_secs_f64())
}

/// Plugin that prints the soak diagnostics
pub struct SoakPlugin;

/// Counters for the current one-second interval
#[derive(Resource)]
struct SoakStats {
    last_report: Instant,
    last_frame: Instant,
    frames: u32,
    fixed: u32,
    frame_max: Duration,
    exit_after: Option<f64>,
}

impl Plugin for SoakPlugin {
    fn build(&self, app: &mut App) {
        let start = *START.get_or_init(Instant::now);
        let previous = std::panic::take_hook();
        std::panic::set_hook(Box::new(move |info| {
            println!("SOAK_PANIC t={:.3} wall={:.3}", uptime(), wall());
            previous(info);
        }));
        if let Some(wait) = std::env::var("SOAK_FRAME_WAIT_US")
            .ok()
            .and_then(|wait| wait.parse::<u64>().ok())
        {
            println!("SOAK_FRAME_WAIT_US={wait}");
            ScheduleRunnerPlugin::run_loop(Duration::from_micros(wait)).build(app);
        }
        app.insert_resource(SoakStats {
            last_report: start,
            last_frame: start,
            frames: 0,
            fixed: 0,
            frame_max: Duration::ZERO,
            exit_after: std::env::var("SOAK_EXIT_AFTER_S")
                .ok()
                .and_then(|after| after.parse::<f64>().ok()),
        })
        .add_systems(FixedUpdate, count_fixed_step)
        .add_systems(Last, report);
    }
}

/// Count the fixed steps of the current interval
fn count_fixed_step(mut stats: ResMut<SoakStats>) {
    stats.fixed += 1;
}

/// Number of entities that match the filter
fn count<F: bevy::ecs::query::QueryFilter>(world: &mut World) -> usize {
    world.query_filtered::<(), F>().iter(world).count()
}

/// Count the frame, and print the counters once a second
fn report(world: &mut World) {
    let now = Instant::now();
    let due = {
        let mut stats = world.resource_mut::<SoakStats>();
        let frame = now - stats.last_frame;
        stats.last_frame = now;
        stats.frames += 1;
        stats.frame_max = stats.frame_max.max(frame);
        now - stats.last_report >= Duration::from_secs(1)
    };
    if !due {
        return;
    }
    let (interval, frames, fixed, frame_max) = {
        let mut stats = world.resource_mut::<SoakStats>();
        let counters = (
            now - stats.last_report,
            stats.frames,
            stats.fixed,
            stats.frame_max,
        );
        stats.last_report = now;
        stats.frames = 0;
        stats.fixed = 0;
        stats.frame_max = Duration::ZERO;
        counters
    };

    if world
        .resource::<SoakStats>()
        .exit_after
        .is_some_and(|after| uptime() >= after)
    {
        println!("SOAK_EXIT t={:.3}", uptime());
        world.write_message(AppExit::Success);
    }

    let tick = world.resource::<LocalTimeline>().tick().0;
    let peers = world.resource::<PeerMetadata>().mapping.len();
    let clients = count::<With<ClientOf>>(world);
    let connected = count::<(With<ClientOf>, With<Connected>)>(world);
    let sessions = world
        .query::<&Name>()
        .iter(world)
        .filter(|name| name.as_str() == "WebSocketClientOf")
        .count();
    let states = count::<With<SharedGameState>>(world);
    let tetrominoes = count::<With<Tetromino>>(world);
    let blocks = count::<With<Block>>(world);
    let orphans = count::<(
        Or<(With<SharedGameState>, With<Tetromino>, With<Block>)>,
        Without<ControlledBy>,
    )>(world);
    let mut owned: Vec<usize> = world
        .query_filtered::<&ControlledByRemote, With<ClientOf>>()
        .iter(world)
        .map(RelationshipTarget::len)
        .collect();
    owned.sort_unstable();
    let owned_total: usize = owned.iter().sum();
    let owned_max = owned.last().copied().unwrap_or(0);
    let owned_list = owned
        .iter()
        .map(usize::to_string)
        .collect::<Vec<_>>()
        .join(",");
    let entities = world.entities().count_spawned();
    let entity_slots = world.entities().len();
    let archetypes = world.archetypes().len();

    println!(
        "SOAK t={:.3} wall={:.3} interval_ms={:.1} tick={tick} fixed={fixed} frames={frames} \
         frame_max_ms={:.3} clients={clients} connected={connected} sessions={sessions} \
         peers={peers} entities={entities} entity_slots={entity_slots} archetypes={archetypes} \
         states={states} tetrominoes={tetrominoes} blocks={blocks} orphans={orphans} \
         owned_total={owned_total} owned_max={owned_max} owned=[{owned_list}]",
        uptime(),
        wall(),
        interval.as_secs_f64() * 1e3,
        frame_max.as_secs_f64() * 1e3,
    );
}
