// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Changes to the distance that a scroll event moves along one axis.

use std::{fmt, num::NonZeroU8};

use super::Delta;

/// Change to the distance along one axis
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Rewrite {
    /// Lines that a wheel step scrolls in place of its accelerated distance
    pub lines: Option<NonZeroU8>,
    /// Whether the direction is reversed
    pub reverse: bool,
}

impl Rewrite {
    /// Returns whether the rewrite leaves every distance as it is.
    pub fn is_identity(self) -> bool {
        self == Self::default()
    }

    /// Fixes the distance to whole lines, then reverses it.
    pub fn apply(self, delta: Delta) -> Delta {
        let stepped = self.lines.map_or(delta, |lines| delta.discrete(lines));
        if self.reverse {
            stepped.reversed()
        } else {
            stepped
        }
    }
}

impl fmt::Display for Rewrite {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match (self.reverse, self.lines) {
            (false, None) => f.write_str("unchanged"),
            (true, None) => f.write_str("reversed"),
            (false, Some(lines)) => write!(f, "{lines} {}", noun(lines)),
            (true, Some(lines)) => write!(f, "reversed, {lines} {}", noun(lines)),
        }
    }
}

/// Returns "line" or "lines" to follow `lines`.
pub(super) fn noun(lines: NonZeroU8) -> &'static str {
    if lines == NonZeroU8::MIN {
        "line"
    } else {
        "lines"
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const THREE: NonZeroU8 = NonZeroU8::new(3).unwrap();

    const WHEEL: Delta = Delta {
        line: 1,
        fixed: 0.1,
        point: 1,
        hid: Some(-1.0),
    };

    #[test]
    fn default_changes_nothing() {
        assert!(Rewrite::default().is_identity());
        assert_eq!(Rewrite::default().apply(WHEEL), WHEEL);
    }

    #[test]
    fn rewrites_fix_lines_and_reverse() {
        let lines = Rewrite {
            lines: Some(THREE),
            reverse: false,
        };
        let reverse = Rewrite {
            lines: None,
            reverse: true,
        };
        let both = Rewrite {
            lines: Some(THREE),
            reverse: true,
        };
        assert_eq!(lines.apply(WHEEL), WHEEL.discrete(THREE));
        assert_eq!(reverse.apply(WHEEL), WHEEL.reversed());
        assert_eq!(
            both.apply(WHEEL),
            Delta {
                line: -3,
                fixed: -3.0,
                point: -30,
                hid: Some(1.0),
            }
        );
        assert!(
            [lines, reverse, both]
                .into_iter()
                .all(|rewrite| !rewrite.is_identity())
        );
    }

    #[test]
    fn rewrites_describe_themselves() {
        [
            (None, false, "unchanged"),
            (None, true, "reversed"),
            (Some(THREE), false, "3 lines"),
            (Some(NonZeroU8::MIN), true, "reversed, 1 line"),
        ]
        .into_iter()
        .for_each(|(lines, reverse, text)| {
            assert_eq!(Rewrite { lines, reverse }.to_string(), text);
        });
    }
}
