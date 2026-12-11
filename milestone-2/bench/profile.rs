// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

//! Per-system timing of the fixed-step game systems, kept in the runner
//! sandbox and never committed to the course repository.
//!
//! This module names the systems of the baseline, so `apply.sh` adds it only
//! to snapshots that define all of them.  It runs the microbenchmark of
//! `bench.rs` with marker systems ordered between the chained game systems.
//! The time between two markers includes the commands that the system between
//! them queues and the observers that these commands trigger, such as
//! `update_score` after `delete_full_lines`.

use std::time::{Duration, Instant};

use bevy::prelude::*;
use serde_json::{Map, Value, json};

use super::bench::{
    InputCosts, MicroRun, Settings, check_snapshot, init_logging, median, meta, micros, seed,
    write_json,
};
use crate::game_logic::{deactivate_if_stuck, delete_full_lines, gravity, spawn_next_tetromino};

/// Fixed-step game systems in the order they run
const SYSTEMS: [&str; 4] = [
    "gravity",
    "deactivate_if_stuck",
    "delete_full_lines",
    "spawn_next_tetromino",
];

/// Time spent in each system since the measurement started
#[derive(Resource, Default)]
struct SystemTiming {
    last: Option<Instant>,
    totals: [Duration; 4],
}

/// Add the time since the previous marker to system `I - 1`, then note the
/// time unless this is the last marker
fn mark<const I: usize>(mut timing: ResMut<SystemTiming>) {
    let now = Instant::now();
    if let (Some(last), Some(index)) = (timing.last, I.checked_sub(1)) {
        timing.totals[index] += now - last;
    }
    timing.last = (I < SYSTEMS.len()).then_some(now);
}

/// Order a marker before, between and after the chained game systems
fn add_markers(app: &mut App) {
    app.init_resource::<SystemTiming>().add_systems(
        FixedUpdate,
        (
            mark::<0>.before(gravity),
            mark::<1>.after(gravity).before(deactivate_if_stuck),
            mark::<2>
                .after(deactivate_if_stuck)
                .before(delete_full_lines),
            mark::<3>
                .after(delete_full_lines)
                .before(spawn_next_tetromino),
            mark::<4>.after(spawn_next_tetromino),
        ),
    );
}

/// Run one repetition and return the mean time per tick of each system and of
/// the whole fixed step, in microseconds
fn profile_rep(clients: usize, settings: &Settings, seed: u64) -> Value {
    let mut run = MicroRun::new(clients, settings, seed, add_markers);
    let mut costs = InputCosts::default();
    (0..settings.warmup).for_each(|_| {
        run.tick(&mut costs);
    });
    *run.app_mut().world_mut().resource_mut::<SystemTiming>() = SystemTiming::default();
    let fixed: Duration = (0..settings.ticks)
        .map(|_| run.tick(&mut costs).fixed)
        .sum();
    let per_tick = |total: Duration| micros(total) / settings.ticks as f64;
    let totals = run.app_mut().world().resource::<SystemTiming>().totals;
    let systems: Map<String, Value> = SYSTEMS
        .iter()
        .zip(totals)
        .map(|(name, total)| (name.to_string(), json!(per_tick(total))))
        .collect();
    json!({"systems": systems, "fixed": per_tick(fixed)})
}

/// Median over repetitions of the number at a JSON pointer
fn median_at(reps: &[Value], pointer: &str) -> f64 {
    median(
        reps.iter()
            .filter_map(|rep| rep.pointer(pointer).and_then(Value::as_f64))
            .collect(),
    )
}

/// Median over repetitions of each system's time and of the fixed step
fn summarize_profile(reps: &[Value]) -> Value {
    let systems: Map<String, Value> = SYSTEMS
        .iter()
        .map(|name| {
            (
                name.to_string(),
                json!(median_at(reps, &format!("/systems/{name}"))),
            )
        })
        .collect();
    json!({"systems": systems, "fixed": median_at(reps, "/fixed")})
}

#[test]
#[ignore = "benchmark; run it explicitly with --ignored"]
fn server_profile() {
    check_snapshot();
    init_logging();
    let settings = Settings::from_env();
    let results: Vec<Value> = settings
        .micro_clients
        .iter()
        .map(|&clients| {
            let reps: Vec<Value> = (0..settings.reps)
                .map(|rep| profile_rep(clients, &settings, seed(clients, rep)))
                .collect();
            eprintln!("profile N={clients}: {}", summarize_profile(&reps));
            json!({"clients": clients, "summary": summarize_profile(&reps), "reps": reps})
        })
        .collect();
    write_json(
        "BENCH_PROFILE_OUT",
        &json!({"kind": "profile", "meta": meta(&settings), "profile": results}),
    );
}
