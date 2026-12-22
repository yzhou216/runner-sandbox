// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Measures of the texts of the cue list, as the text engine sets them

use std::{cell::RefCell, collections::HashMap, sync::LazyLock};

use iced::{
    Font, Size,
    advanced::text::{self as core_text, Paragraph as _},
    alignment,
    font::Weight,
    widget::text::{LineHeight, Shaping, Wrapping},
};
use unicode_width::UnicodeWidthStr;

use super::super::{INDENT, layout::Layout};
use crate::{
    back::{Cue, Kind},
    front::view::{FONT, Paragraph, TEXT_SIZE, char_width, columns_width, line_height},
};

/// Entries that the memory of measured texts keeps before it starts over
const KEPT: usize = 8192;

/// How the cells of the list wrap a text that has a word too wide for them
pub(super) const BROKEN: Wrapping = Wrapping::WordOrGlyph;

/// Returns the width of what lies before the name of `cue` in its cell: the
/// indent of its depth and the mark of a group, or the gutter that stands for it
pub(super) fn named(layout: &Layout, cue: &Cue) -> f32 {
    let indent = columns_width(usize::from(layout.depth(cue)) * INDENT);
    let mark = if cue.kind == Kind::Group {
        *MARK
    } else {
        columns_width(layout.gutter())
    };
    indent + mark
}

/// Width of the mark of a group, as a text draws it, measured once,
/// since the font stays the same while the program runs
static MARK: LazyLock<f32> =
    LazyLock::new(|| paragraph("- ", f32::INFINITY, Weight::Normal, BROKEN).min_width());

/// Returns the lines that `text` takes in `width` pixels, where each line
/// that the text breaks at begins another
pub(super) fn lines(text: &str, width: f32, weight: Weight, wrapping: Wrapping) -> usize {
    text.split('\n')
        .map(|part| {
            // Columns of a text that is not ASCII, or is bold, are not those of the font
            let fits = weight == Weight::Normal
                && part.is_ascii()
                && within(part.width(), char_width(), width);
            if fits {
                1
            } else {
                measured(part, width, weight, wrapping)
            }
        })
        .sum()
}

/// Returns whether `columns` columns of the font, each `column` pixels wide,
/// fit in `width` pixels as the text engine sets them.  The engine adds the
/// width of one glyph to another, which comes to the product of the columns
/// only while each sum is a float of its own, as it is for a font whose em
/// is a power of two units, so that a column as wide as its widest text
/// holds that text.  Past that, a text with less than a pixel to spare goes
/// to the engine, whatever its rounding.
fn within(columns: usize, column: f32, width: f32) -> bool {
    let slack = if columns <= exact(column) { 0.0 } else { 1.0 };
    columns as f32 * column <= width - slack
}

/// Returns the most columns `column` pixels wide whose widths add up without
/// rounding in any order, since each multiple of the odd part of the
/// significand of the width up to 2^24 is a float of its own
fn exact(column: f32) -> usize {
    let significand = (column.to_bits() & 0x007f_ffff) | 0x0080_0000;
    (1 << 24) / (significand >> significand.trailing_zeros()) as usize
}

/// Returns the lines that the text engine breaks `text` into in `width`
/// pixels, as a text of the list is drawn, which it remembers
fn measured(text: &str, width: f32, weight: Weight, wrapping: Wrapping) -> usize {
    thread_local! {
        static KNOWN: RefCell<HashMap<(String, u32, Weight, Wrapping), usize>> = RefCell::default();
    }
    let key = (text.to_owned(), width.to_bits(), weight, wrapping);
    KNOWN.with_borrow_mut(|known| {
        if known.len() >= KEPT {
            known.clear();
        }
        *known.entry(key).or_insert_with(|| {
            let height = paragraph(text, width, weight, wrapping).min_bounds().height;
            ((height / line_height()).round() as usize).max(1)
        })
    })
}

/// Returns `text` as a cell of the list sets it in `width` pixels
fn paragraph(text: &str, width: f32, weight: Weight, wrapping: Wrapping) -> Paragraph {
    Paragraph::with_text(core_text::Text {
        content: text,
        bounds: Size::new(width, f32::INFINITY),
        size: TEXT_SIZE,
        line_height: LineHeight::default(),
        font: Font { weight, ..FONT },
        align_x: core_text::Alignment::Default,
        align_y: alignment::Vertical::Top,
        shaping: Shaping::Auto,
        wrapping,
    })
}

#[cfg(test)]
mod tests;
