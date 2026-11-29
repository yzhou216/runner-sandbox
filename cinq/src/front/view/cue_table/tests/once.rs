// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Test that a view of the cue list works out each text of each cue once, for
//! the widths of the columns and for the cells alike

use std::cell::Cell;

use strum::VariantArray;

use super::super::{Column, columns::TEXTS, list};
use crate::{
    back::{Cue, CueId, Kind, fresh},
    front::fixtures::app_of,
};

#[test]
fn a_view_works_out_each_text_of_each_cue_once_in_a_wide_room_and_a_narrow_one() {
    let cue = |id: u32, kind: Kind, depth: u8| {
        Cue::new(CueId(id), id.to_string(), kind, "Cue")
            .depth(depth)
            .collapsed(kind == Kind::Group)
            .build()
    };
    let cues = vec![
        cue(1, Kind::Group, 0),
        cue(2, Kind::Memo, 1),
        cue(3, Kind::Memo, 1),
        cue(4, Kind::Wait, 0),
        cue(5, Kind::Memo, 0),
    ];
    let count = cues.len() * Column::VARIANTS.len();
    let app = app_of(fresh(cues));
    // Wide enough for every column, and too narrow for the Target column, so
    // that the collapsed group tells its count in its name
    [1000.0, 150.0].into_iter().for_each(|room| {
        TEXTS.with(|texts| texts.set(0));
        drop(list(&app, room));
        assert_eq!(TEXTS.with(Cell::get), count, "{room}");
    });
}
