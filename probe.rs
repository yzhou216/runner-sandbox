// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

//! Sandbox-only measurements, copied into a snapshot by `instrument.sh`.
//!
//! Prints a `PROBE` line to the browser console about once a second with the
//! frames since the last line and, averaged over them, the time per frame in
//! the main schedules (`main_ms`), in the main schedules and the render app
//! together (`busy_ms`), in `redraw_board` (`board_us`), and in both
//! `redraw_side_board` systems together (`side_us`).  It also prints the
//! tiles repainted, the number of `ColorMaterial` assets, and the material
//! assets added and removed since the last line.

#![allow(missing_docs)]

use std::cell::Cell;
use std::thread::LocalKey;

use bevy::asset::AssetEvent;
use bevy::platform::time::Instant;
use bevy::prelude::*;
use bevy::render::{Render, RenderApp, RenderSystems};

thread_local! {
    pub static REDRAW_BOARD: Cell<f64> = const { Cell::new(0.0) };
    pub static REDRAW_SIDE: Cell<f64> = const { Cell::new(0.0) };
    static MAIN: Cell<f64> = const { Cell::new(0.0) };
    static BUSY: Cell<f64> = const { Cell::new(0.0) };
    static FRAMES: Cell<u32> = const { Cell::new(0) };
    static PAINTED: Cell<u32> = const { Cell::new(0) };
    static FRAME_START: Cell<Option<Instant>> = const { Cell::new(None) };
}

fn add(total: &'static LocalKey<Cell<f64>>, seconds: f64) {
    total.with(|total| total.set(total.get() + seconds));
}

fn take<T: Copy + Default>(value: &'static LocalKey<Cell<T>>) -> T {
    value.with(|value| value.replace(T::default()))
}

/// Adds the time from its creation to its drop to the given total
pub struct Span {
    total: &'static LocalKey<Cell<f64>>,
    start: Instant,
}

impl Span {
    pub fn new(total: &'static LocalKey<Cell<f64>>) -> Self {
        Self {
            total,
            start: Instant::now(),
        }
    }
}

impl Drop for Span {
    fn drop(&mut self) {
        add(self.total, self.start.elapsed().as_secs_f64());
    }
}

/// Count one repainted tile
pub fn painted() {
    PAINTED.with(|count| count.set(count.get() + 1));
}

fn frame_start() {
    FRAME_START.with(|start| start.set(Some(Instant::now())));
    FRAMES.with(|count| count.set(count.get() + 1));
}

fn main_end() {
    if let Some(start) = FRAME_START.with(Cell::get) {
        add(&MAIN, start.elapsed().as_secs_f64());
    }
}

fn render_end() {
    if let Some(start) = FRAME_START.with(Cell::take) {
        add(&BUSY, start.elapsed().as_secs_f64());
    }
}

#[derive(Resource)]
struct Report {
    start: Instant,
    last: Instant,
    added: u32,
    removed: u32,
}

fn count_materials(
    mut events: MessageReader<AssetEvent<ColorMaterial>>,
    mut report: ResMut<Report>,
) {
    events.read().for_each(|event| match event {
        AssetEvent::Added { .. } => report.added += 1,
        AssetEvent::Removed { .. } => report.removed += 1,
        _ => {}
    });
}

fn print_report(mut report: ResMut<Report>, materials: Res<Assets<ColorMaterial>>) {
    let now = Instant::now();
    let seconds = now.duration_since(report.last).as_secs_f64();
    if seconds < 1.0 {
        return;
    }
    let frames = take(&FRAMES);
    let per_frame = f64::from(frames.max(1));
    let line = format!(
        "PROBE t={:.3} seconds={:.3} frames={} main_ms={:.4} busy_ms={:.4} \
         board_us={:.2} side_us={:.2} painted={} materials={} added={} removed={}",
        now.duration_since(report.start).as_secs_f64(),
        seconds,
        frames,
        take(&MAIN) * 1e3 / per_frame,
        take(&BUSY) * 1e3 / per_frame,
        take(&REDRAW_BOARD) * 1e6 / per_frame,
        take(&REDRAW_SIDE) * 1e6 / per_frame,
        take(&PAINTED),
        materials.len(),
        report.added,
        report.removed,
    );
    web_sys::console::log_1(&line.into());
    report.last = now;
    report.added = 0;
    report.removed = 0;
}

pub struct ProbePlugin;

impl Plugin for ProbePlugin {
    fn build(&self, app: &mut App) {
        let now = Instant::now();
        app.insert_resource(Report {
            start: now,
            last: now,
            added: 0,
            removed: 0,
        })
        .add_systems(First, frame_start)
        .add_systems(Last, (count_materials, main_end, print_report).chain());
        match app.get_sub_app_mut(RenderApp) {
            Some(render_app) => {
                render_app.add_systems(Render, render_end.in_set(RenderSystems::PostCleanup));
            }
            None => web_sys::console::log_1(&"PROBE no render app".into()),
        }
    }
}
