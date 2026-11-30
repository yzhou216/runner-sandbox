// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Whether a plain text fits a width, from the advances of the font that
//! iced resolves
//!
//! The font is monospace by request only: a system may resolve another one,
//! whose advance is not that of the digit zero.  The advance of each ASCII
//! character is therefore measured through the text engine, once, with the
//! font and size of the cells.

use std::sync::LazyLock;

use iced::{advanced::text::Paragraph as _, font::Weight};

use super::paragraph;

/// Largest share of its width by which a text may differ from the sum of the
/// advances of its characters, as kerning or rounding may leave it
const SLACK: f32 = 0.02;

/// Pixels that a text must also have to spare
const SPARE: f32 = 1.0;

/// Advances of the ASCII characters, which are infinite for a control
/// character, whose width is no measure of anything
static ADVANCES: LazyLock<[f32; 128]> = LazyLock::new(|| {
    // A bar on each side keeps a space from measuring as nothing
    let framed = |text: &str| paragraph(text, f32::INFINITY, Weight::Normal).min_width();
    let bars = framed("||");
    std::array::from_fn(|code| {
        let character = char::from(code as u8);
        if character.is_ascii_control() {
            f32::INFINITY
        } else {
            framed(&format!("|{character}|")) - bars
        }
    })
});

/// Returns whether the ASCII `text` leaves its engine room to spare in
/// `width` pixels, so that it takes one line however the engine rounds
pub(super) fn fits(text: &str, width: f32) -> bool {
    text.bytes()
        .map(|byte| ADVANCES.get(usize::from(byte)).copied())
        .sum::<Option<f32>>()
        .is_some_and(|sum| sum + (SPARE + SLACK * width) <= width)
}

#[cfg(test)]
mod tests {
    use super::{super::measured, *};

    #[test]
    fn a_text_that_fits_takes_one_line_in_the_engine_for_every_width() {
        let texts = [
            "Cue",
            "a-b/c.d_e",
            "Wi mm00 iii WWW 000 -.-/",
            "A cue with a rather longer name to wrap somewhere",
            "x",
            "",
        ];
        let widths = (0..400).map(|step| 4.0 + step as f32 * 3.7);
        widths.for_each(|width| {
            texts
                .iter()
                .filter(|text| fits(text, width))
                .for_each(|text| {
                    assert_eq!(
                        measured(text, width, Weight::Normal),
                        1,
                        "{text:?} in {width}"
                    );
                });
        });
    }

    #[test]
    fn a_text_of_control_characters_never_fits() {
        assert!(!fits("a\tb", f32::MAX));
    }

    #[test]
    fn a_long_text_does_not_fit_a_narrow_width() {
        assert!(!fits("a long text", 40.0));
    }
}
