// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use crate::front::{
    message::{Height, Page},
    update::rows::{
        paging::{landing, viewport::Shape},
        viewing::{in_view, place, scroll},
    },
};

/// Pixels that the view of the rows with different heights shows
const VIEW: f32 = 400.0;

/// Returns the heights of 60 rows, the first ten of which wrap onto a second
/// line, as rows with a long file name do
fn mixed() -> Vec<f32> {
    (0..60)
        .map(|row| if row < 10 { 50.0 } else { 30.0 })
        .collect()
}

/// Returns the shape that the measure finds for rows of `heights`
fn measured(heights: &[f32], scrolled: f32) -> Shape {
    Shape {
        view: VIEW,
        content: heights.iter().sum(),
        scrolled,
    }
}

/// Returns the share of `row` that the view shows from `offset` on
fn showing(heights: &[f32], row: usize, offset: f32) -> f32 {
    let top: f32 = heights[..row].iter().sum();
    let (from, to) = (top.max(offset), (top + heights[row]).min(offset + VIEW));
    (to - from).max(0.0) / heights[row]
}

/// Returns the first and the last row that show more than half of themselves
fn rows_shown(heights: &[f32], offset: f32) -> (usize, usize) {
    let shown = |row: &usize| showing(heights, *row, offset) > 0.5;
    let rows = 0..heights.len();
    let first = rows.clone().find(shown).expect("a row in view");
    (first, rows.rev().find(shown).expect("a row in view"))
}

#[test]
#[ignore = "H and L take the rows to be as tall as the average, so rows that wrap put them out of view"]
fn h_and_l_select_the_first_and_the_last_row_in_view_whatever_the_heights() {
    let heights = mixed();
    let at = |scrolled| {
        let shape = measured(&heights, scrolled);
        [Height::Top, Height::Bottom].map(|height| in_view(height, None, shape, 60).map(|l| l.row))
    };
    let (first, last) = rows_shown(&heights, 0.0);
    assert_eq!(at(0.0), [Some(first), Some(last)]);
    let (first, last) = rows_shown(&heights, 1000.0);
    assert_eq!(at(1000.0), [Some(first), Some(last)]);
}

#[test]
#[ignore = "a page takes the rows to be as tall as the average, so rows that wrap put the selection out of view"]
fn a_page_selects_the_first_or_the_last_row_in_view_whatever_the_heights() {
    let heights = mixed();
    let page = |page, scrolled, current| {
        landing(
            page,
            None,
            None,
            measured(&heights, scrolled),
            60,
            Some(current),
        )
        .map(|landing| (landing.offset, landing.row))
        .expect("rows to land on")
    };
    let (offset, row) = page(Page::WholeDown, 0.0, 0);
    assert_eq!(row, rows_shown(&heights, offset).0);
    let (offset, row) = page(Page::WholeUp, 1000.0, 59);
    assert_eq!(row, rows_shown(&heights, offset).1);
}

#[test]
#[ignore = "z takes the rows to be as tall as the average, so rows that wrap leave the selected row out of place"]
fn z_puts_the_selected_row_at_the_top_or_the_bottom_whatever_the_heights() {
    let heights = mixed();
    let shape = measured(&heights, 0.0);
    let offset = |height| place(height, shape, 60, 30).map(|landing| landing.offset);
    let top: f32 = heights[..30].iter().sum();
    assert_eq!(offset(Height::Top), Some(top));
    let bottom = top + heights[30];
    assert_eq!(offset(Height::Bottom), Some(bottom - VIEW));
}

/// Returns the shape of 60 rows of 20 pixels in a view of 10, which is shorter
/// than a row
fn sliver(scrolled: f32) -> Shape {
    Shape {
        view: 10.0,
        content: 1200.0,
        scrolled,
    }
}

#[test]
fn a_view_shorter_than_a_row_moves_by_one_row_and_selects_the_row_that_it_shows() {
    let page = |page, scrolled, current| {
        landing(page, None, None, sliver(scrolled), 60, Some(current))
            .map(|landing| (landing.offset, landing.row))
    };
    assert_eq!(page(Page::HalfDown, 0.0, 3), Some((20.0, 4)));
    assert_eq!(page(Page::HalfUp, 100.0, 9), Some((80.0, 8)));
    assert_eq!(page(Page::WholeDown, 0.0, 0), Some((20.0, 1)));
    assert_eq!(page(Page::WholeUp, 100.0, 9), Some((80.0, 4)));
    let row = |height| in_view(height, None, sliver(100.0), 60).map(|landing| landing.row);
    assert_eq!(
        [Height::Top, Height::Middle, Height::Bottom].map(row),
        [Some(5); 3]
    );
    let scrolled = scroll(1, sliver(100.0), 60, Some(5));
    assert_eq!(scrolled.map(|l| (l.offset, l.row)), Some((120.0, 6)));
    let offset = |height| place(height, sliver(0.0), 60, 30).map(|landing| landing.offset);
    let heights = [Height::Top, Height::Middle, Height::Bottom];
    assert_eq!(heights.map(offset), [Some(600.0), Some(605.0), Some(610.0)]);
}

#[test]
fn a_page_in_a_list_shorter_than_its_view_goes_to_the_first_or_the_last_row() {
    // Five rows of 20 pixels in a view of 400
    let shape = Shape {
        view: 400.0,
        content: 100.0,
        scrolled: 0.0,
    };
    let page = |page, current| {
        landing(page, None, None, shape, 5, Some(current))
            .map(|landing| (landing.offset, landing.row))
    };
    assert_eq!(page(Page::HalfDown, 1), Some((0.0, 4)));
    assert_eq!(page(Page::WholeDown, 1), Some((0.0, 4)));
    assert_eq!(page(Page::HalfUp, 3), Some((0.0, 0)));
    assert_eq!(page(Page::WholeUp, 3), Some((0.0, 0)));
}
