//! Diagnostic logging added in the runner sandbox for the multi-client demo.
//! It is not part of the game.

use std::collections::BTreeMap;

use bevy::ecs::relationship::RelationshipTarget;
use bevy::prelude::*;
use lightyear::prelude::{ControlledBy, ControlledByRemote, Disconnected};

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

/// Count the entities that a client still owns.
fn owned_count(owned: &Query<&ControlledByRemote>, client: Entity) -> usize {
    owned.get(client).map(|owned| owned.len()).unwrap_or(0)
}

/// Log when lightyear marks a client as disconnected, which despawns the
/// entities it owns with a session-based lifetime.
pub fn log_disconnected(trigger: On<Add, Disconnected>, owned: Query<&ControlledByRemote>) {
    info!(
        "client {:?} is now Disconnected, owning {} entities",
        trigger.entity,
        owned_count(&owned, trigger.entity)
    );
}

/// Log what is left for `despawn_owned_entities` when a client entity that
/// owns entities is despawned.
pub fn log_client_despawn(trigger: On<Despawn, ControlledByRemote>, owned: Query<&ControlledByRemote>) {
    info!(
        "client {:?} despawned, still owning {} entities for despawn_owned_entities",
        trigger.entity,
        owned_count(&owned, trigger.entity)
    );
}
