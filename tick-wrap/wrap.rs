// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

// From: Claude Code (AI-generated)

//! Sandbox-only check that the server keeps a client connected past the point
//! where lightyear's 16-bit tick wraps around.

use bevy::prelude::*;
use common::Game;
use common::config::{BagType, GameConfig};
use common::data::{Obstacle, SharedGameState};

use super::net::Runner;

// Frames until the tick wraps around, plus 16 s at 64 Hz
const STEPS: usize = 65536 + 1024;

// Clear the board on every fixed step so that the game never ends
fn clear_obstacles(obstacles: Query<Entity, With<Obstacle>>, mut commands: Commands) {
    obstacles
        .iter()
        .for_each(|entity| commands.entity(entity).despawn());
}

#[test]
fn survives_tick_wrap() {
    let mut runner = Runner::new(GameConfig {
        bag: BagType::Deterministic,
        ..default()
    });
    runner
        .server
        .add_systems(FixedUpdate, clear_obstacles.after(Game));

    (0..STEPS).for_each(|_| runner.step());

    let world = runner.server.world_mut();
    assert_eq!(
        world.query::<&SharedGameState>().iter(world).count(),
        1,
        "The client must still be connected and playing"
    );
}
