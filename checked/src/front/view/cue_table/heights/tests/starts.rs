// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Tests that a few rows under a spacer lie, with all that their cells hold,
//! where the whole table lays them, to the last bit, whichever row they start
//! at, in a list so long that its sums pass powers of two

use std::rc::Rc;

use iced::{Rectangle, Size, advanced::layout::Layout as Placed};

use super::cues;
use crate::{
    back::fresh,
    front::{
        App,
        view::{
            cue_table::{
                Column, HALF_SEPARATOR, cells::Header, fitting::fitting, heights::heights,
                layout::Layout, table_of,
            },
            widget::probe::Rig,
        },
    },
};

/// Rows that each table under a spacer builds
const BUILT: usize = 4;

/// Powers of two that the sums of a long list pass
const POWERS: [f32; 4] = [8_192.0, 16_384.0, 32_768.0, 65_536.0];

/// Returns the bounds of `layout` and of all that lies under it
fn bounds_under(layout: Placed<'_>) -> Vec<Rectangle> {
    std::iter::once(layout.bounds())
        .chain(layout.children().flat_map(bounds_under))
        .collect()
}

#[test]
fn rows_under_a_spacer_lie_where_the_whole_table_lays_them_from_any_row() {
    let room = 1024.0;
    let app = App {
        workspace: fresh(cues(2_400, true)),
        ..App::default()
    };
    let layout = Rc::new(Layout::of(&app.workspace, app.current()));
    let columns = fitting(&app, &layout, room);
    let counting = columns.iter().all(|&(column, _)| column != Column::Target);
    let worked = heights(&app, &layout, &columns, room, counting).expect("a prediction");
    let (last, _) = worked.span(worked.count() - 1).expect("a last row");
    assert!(
        last > 65_536.0,
        "the list ends at {last}, short of a power of two"
    );
    let whole = Rig::sized(
        table_of(
            &app,
            &layout,
            &columns,
            counting,
            Header::Blank,
            layout.rows(),
        )
        .padding_y(0)
        .into(),
        Size::new(room, f32::INFINITY),
    );
    let whole_cells: Vec<_> = whole.layout().children().collect();
    // Every row near a power of two, where the grid of the sums changes, and a sample of the rest
    let near = |start: usize| {
        let (top, _) = worked.span(start).expect("a row in the list");
        POWERS.iter().any(|power| (top - power).abs() < 150.0)
    };
    (1..worked.count() - BUILT)
        .filter(|&start| start % 61 == 0 || near(start))
        .for_each(|start| {
            let built = Rig::sized(
                table_of(
                    &app,
                    &layout,
                    &columns,
                    counting,
                    Header::Spacer(worked.origin(start)),
                    layout.rows_in(start..start + BUILT),
                )
                .padding_y(HALF_SEPARATOR)
                .separator_y(0)
                .into(),
                Size::new(room, f32::INFINITY),
            );
            built
                .layout()
                .children()
                .skip(columns.len())
                .zip(&whole_cells[(start + 1) * columns.len()..])
                .for_each(|(cell, whole)| {
                    assert_eq!(
                        bounds_under(cell),
                        bounds_under(*whole),
                        "a cell of the rows that start at {start}"
                    );
                });
        });
}
