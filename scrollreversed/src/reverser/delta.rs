// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Distance that a scroll event moves along one axis.

use std::num::NonZeroU8;

/// Pixels per line in the scroll events that CoreGraphics creates in lines,
/// the default that `CGEventSourceGetPixelsPerLine` reports
const POINTS_PER_LINE: i64 = 10;

/// Distance along one axis, in each field of a scroll event that carries it
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Delta {
    /// Whole lines
    pub line: i64,
    /// Lines with a fractional part
    pub fixed: f64,
    /// Pixels
    pub point: i64,
    /// Distance in the embedded HID event, if the event has one
    pub hid: Option<f64>,
}

impl Delta {
    /// Returns the same distance in the opposite direction.
    pub fn reversed(self) -> Self {
        Self {
            line: self.line.wrapping_neg(),
            fixed: -self.fixed,
            point: self.point.wrapping_neg(),
            hid: self.hid.map(|hid| -hid),
        }
    }

    /// Returns a distance of `lines` whole lines in the same direction, or
    /// the distance as it is if it does not move.
    ///
    /// The line, fixed-point, and point deltas agree as they do in an event
    /// that CoreGraphics creates in lines.  The HID event keeps its distance,
    /// which is not accelerated: the scroll filter of IOHIDFamily attaches
    /// the accelerated distance as a child event instead.
    pub fn discrete(self, lines: NonZeroU8) -> Self {
        self.direction().map_or(self, |direction| {
            let lines = direction * i32::from(lines.get());
            Self {
                line: lines.into(),
                fixed: lines.into(),
                point: i64::from(lines) * POINTS_PER_LINE,
                ..self
            }
        })
    }

    /// Returns 1 or -1 for the direction of the fractional lines, or of the
    /// whole lines if those are zero, or `None` for no movement.
    ///
    /// The fractional lines are what AppKit reports as the delta.  The point
    /// delta is left out, as Chromium finds that it does not follow Shift to
    /// the horizontal axis as the other two do.
    fn direction(&self) -> Option<i32> {
        self.fixed
            .partial_cmp(&0.0)
            .filter(|order| order.is_ne())
            .or_else(|| Some(self.line.cmp(&0)).filter(|order| order.is_ne()))
            .map(|order| if order.is_gt() { 1 } else { -1 })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const WHEEL: Delta = Delta {
        line: 1,
        fixed: 0.7,
        point: 7,
        hid: Some(-1.0),
    };

    #[test]
    fn reversal_negates_every_field() {
        assert_eq!(
            WHEEL.reversed(),
            Delta {
                line: -1,
                fixed: -0.7,
                point: -7,
                hid: Some(1.0),
            }
        );
        assert_eq!(WHEEL.reversed().reversed(), WHEEL);
    }

    #[test]
    fn reversal_keeps_a_missing_hid_event_missing() {
        let delta = Delta { hid: None, ..WHEEL };
        assert_eq!(delta.reversed().hid, None);
    }

    #[test]
    fn reversal_leaves_no_movement_alone() {
        assert_eq!(Delta::default().reversed(), Delta::default());
    }

    const THREE: NonZeroU8 = NonZeroU8::new(3).unwrap();

    #[test]
    fn steps_scroll_whole_lines_in_their_direction() {
        assert_eq!(
            WHEEL.discrete(THREE),
            Delta {
                line: 3,
                fixed: 3.0,
                point: 30,
                hid: Some(-1.0),
            }
        );
        assert_eq!(
            WHEEL.reversed().discrete(THREE),
            Delta {
                line: -3,
                fixed: -3.0,
                point: -30,
                hid: Some(1.0),
            }
        );
    }

    #[test]
    fn steps_of_any_size_scroll_the_same() {
        [
            (0.1, 1, 1),
            (0.7, 1, 7),
            (1.0, 1, 10),
            (9.5, 10, 95),
            (-0.1, -1, -1),
            (-42.0, -42, -420),
        ]
        .into_iter()
        .for_each(|(fixed, line, point)| {
            let delta = Delta {
                line,
                fixed,
                point,
                hid: None,
            };
            assert_eq!(
                delta.discrete(THREE),
                Delta {
                    line: line.signum() * 3,
                    fixed: fixed.signum() * 3.0,
                    point: point.signum() * 30,
                    hid: None,
                },
                "{delta:?}"
            );
        });
    }

    #[test]
    fn whole_lines_give_the_direction_without_fractional_lines() {
        let delta = Delta {
            line: -1,
            ..Delta::default()
        };
        assert_eq!(delta.discrete(THREE).fixed, -3.0);
    }

    #[test]
    fn points_alone_give_no_direction() {
        let delta = Delta {
            point: 7,
            ..Delta::default()
        };
        assert_eq!(delta.discrete(THREE), delta);
    }

    #[test]
    fn no_movement_stays_still() {
        assert_eq!(Delta::default().discrete(THREE), Delta::default());
        let hid = Delta {
            hid: Some(2.0),
            ..Delta::default()
        };
        assert_eq!(hid.discrete(THREE), hid);
    }

    #[test]
    fn discrete_steps_compose_with_reversal() {
        assert_eq!(
            WHEEL.discrete(THREE).reversed(),
            WHEEL.reversed().discrete(THREE)
        );
    }
}
