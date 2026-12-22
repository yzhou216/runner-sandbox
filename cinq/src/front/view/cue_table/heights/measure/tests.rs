// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::{exact, within};

/// Width of a column of a font whose em is 2048 units, at 16 pixels, for an
/// advance of 1233 units, which is a float of few bits
const EXACT_COLUMN: f32 = 1233.0 / 128.0;

/// Width of a column of a font whose em is 1000 units, at 16 pixels, for an
/// advance of 600 units, worked out as the text engine works it out, which
/// rounds
const ROUNDED_COLUMN: f32 = 600.0 * (1.0 / 1000.0) * 16.0;

#[test]
fn columns_add_up_exactly_as_far_as_their_widths_have_bits_to_spare() {
    assert_eq!(exact(EXACT_COLUMN), (1 << 24) / 1233);
    assert_eq!(exact(1.0), 1 << 24);
    assert_eq!(exact(ROUNDED_COLUMN), 3);
}

#[test]
fn text_fits_a_column_sized_to_it_where_the_columns_add_up_exactly() {
    // Numbers of four digits, in the column that the widest of them sizes,
    // as in a show of thousands of cues, and a name as wide as its room
    [1, 4, 12, 48].into_iter().for_each(|columns| {
        let width = columns as f32 * EXACT_COLUMN;
        assert!(within(columns, EXACT_COLUMN, width), "{columns} columns");
        assert!(
            !within(columns + 1, EXACT_COLUMN, width),
            "{columns} columns and one more"
        );
    });
}

#[test]
fn text_with_less_than_a_pixel_to_spare_goes_to_the_engine_where_the_columns_round() {
    let width = 8.0 * ROUNDED_COLUMN;
    assert!(!within(8, ROUNDED_COLUMN, width));
    assert!(within(8, ROUNDED_COLUMN, width + 1.0));
    assert!(within(2, ROUNDED_COLUMN, 2.0 * ROUNDED_COLUMN));
}
