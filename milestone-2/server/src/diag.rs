//! Diagnostic logging added in the runner sandbox for the multi-client demo.
//! It is not part of the game.

use std::collections::BTreeMap;

use bevy::prelude::*;
use lightyear::prelude::ControlledBy;

/// Log how many entities each client owns, and how many owned entities exist
/// in all.
pub fn log_owned_entities(owned: Query<&ControlledBy>) {
    let counts = owned
        .iter()
        .fold(BTreeMap::<Entity, usize>::new(), |mut counts, controlled_by| {
            *counts.entry(controlled_by.owner).or_default() += 1;
            counts
        });
    let total: usize = counts.values().sum();
    info!("owned entities: total {total}, per client {counts:?}");
}
