//! Scoring subsystem

use super::data::*;
use crate::*;
use bevy::prelude::*;
use lightyear::prelude::ControlledBy;

/// An event denoting that some lines are cleared
#[derive(EntityEvent)]
#[allow(missing_docs)]
pub struct LinesCleared {
    pub lines_cleared: u32,
    #[event_target]
    pub target: Entity,
}

/// Score multiplier for clearing the given number of lines at once
const SCORE_MULTIPLIERS: [u32; 5] = [0, 40, 100, 300, 1200];

/// Update the game state when lines are cleared
pub fn update_score(event: On<LinesCleared>, states: Query<(&mut SharedGameState, &ControlledBy)>) {
    let lines_cleared = event.lines_cleared;
    let Some(multiplier) = SCORE_MULTIPLIERS.get(lines_cleared as usize) else {
        warn!("No score for clearing {lines_cleared} lines at once");
        return;
    };
    let Some(mut state) = take_controlled_by(states, event.target) else {
        return;
    };

    // Score with the level from before the lines were cleared
    state.score += multiplier * (state.level + 1);
    state.lines_cleared += lines_cleared;
    state.lines_cleared_since_last_level += lines_cleared;

    // Level up after (level + 1) * 10 lines, which also speeds up gravity.  The
    // lines past that count toward the next level.
    let lines_to_level_up = (state.level + 1) * 10;
    if state.lines_cleared_since_last_level >= lines_to_level_up {
        state.level += 1;
        state.lines_cleared_since_last_level -= lines_to_level_up;
        let interval = state.drop_interval();
        state.gravity_timer.set_duration(interval);
    }
}
