// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Text of every cell of the cue list, worked out once for a view
//!
//! The widths of the columns, which of them show, and the cells themselves
//! all read the same texts, so that a view of a long list builds each of them
//! once rather than once for each of those.

use strum::VariantArray;
use unicode_width::UnicodeWidthStr;

use super::{
    RADIO, STATE_ROOM, TARGET_MOST,
    columns::{Column, counted_with},
};
use crate::{
    back::{Cue, Groups, Workspace},
    front::view::{char_width, widest},
};

/// Texts of one row, one for each column in the order of [`Column`]
type Row = [String; Column::VARIANTS.len()];

pub(super) struct Texts {
    rows: Vec<Row>,
}

impl Texts {
    /// Works out the text of each column of each cue of the list of `groups`
    pub(super) fn of(workspace: &Workspace, groups: &Groups) -> Self {
        let rows = groups
            .list()
            .cues
            .iter()
            .map(|cue| {
                std::array::from_fn(|column| Column::VARIANTS[column].text(workspace, groups, cue))
            })
            .collect();
        Self { rows }
    }

    /// Returns the text of `column` in the row `row` of the list
    pub(super) fn get(&self, row: usize, column: Column) -> &str {
        &self.rows[row][column as usize]
    }

    /// Returns how many cues the collapsed group `cue` at the row `row`
    /// hides, for the end of its name
    pub(super) fn counted(&self, row: usize, cue: &Cue) -> Option<String> {
        counted_with(cue, || self.get(row, Column::Target))
    }

    /// Returns whether the list shows `column` at all, which a yielding
    /// column that holds no text in any row does not, as it tells nothing.
    /// A list with no cue keeps them all, so that its header names them.
    pub(super) fn shown(&self, column: Column) -> bool {
        !Column::YIELDING.contains(&column)
            || self.rows.is_empty()
            || self.rows.iter().any(|row| !row[column as usize].is_empty())
    }

    /// Returns the columns of the font that the longest text of `column`
    /// takes, its title included
    pub(super) fn widest(&self, column: Column) -> usize {
        self.rows
            .iter()
            .map(|row| widest(row[column as usize].lines()))
            .fold(column.title().width(), usize::max)
    }

    /// Returns the width of `column` in pixels, or none for the name, which
    /// takes the room left
    pub(super) fn width(&self, column: Column) -> Option<f32> {
        let widest = || self.widest(column);
        let width = |columns: usize| columns as f32 * char_width();
        match column {
            Column::Name => None,
            Column::Number => Some(width(widest()) + RADIO),
            Column::Target => Some(width(widest().min(TARGET_MOST))),
            Column::State => Some(width(widest().max(STATE_ROOM))),
            _ => Some(width(widest())),
        }
    }
}
