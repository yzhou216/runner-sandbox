// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Scroll events that CoreGraphics creates, sent through the tap callback.
//!
//! Such events carry no HID event and no gesture phase, so the tap counts
//! them as coming from a mouse.  The HID event is tested on its own.

use std::{
    cell::OnceCell,
    ffi::c_void,
    num::NonZeroU8,
    ptr::{self, NonNull},
};

use super::{Tap, callback};
use crate::{
    macos::{event::ScrollEvent, hid::HidEvent, registry::Registry, sys},
    reverser::{Axis, Delta, Devices, Reverser, Rewrite},
};

const LINE: sys::CGScrollEventUnit = sys::kCGScrollEventUnitLine;
const PIXEL: sys::CGScrollEventUnit = sys::kCGScrollEventUnitPixel;

/// Vertical and horizontal distances of the events in each test, including
/// steps along one axis, along both, and no movement
const DISTANCES: [(sys::CGScrollEventUnit, [(i32, i32); 6]); 2] = [
    (LINE, [(1, 0), (-1, 0), (0, 2), (0, -2), (3, -1), (0, 0)]),
    (
        PIXEL,
        [(7, 0), (-7, 0), (0, 25), (0, -25), (15, -4), (0, 0)],
    ),
];

/// Scroll event created for a test, released on drop
struct Created(NonNull<sys::CGEvent>);

impl Created {
    /// Creates an event that scrolls `vertical` and `horizontal` in `units`.
    fn new(units: sys::CGScrollEventUnit, (vertical, horizontal): (i32, i32)) -> Self {
        // SAFETY: A null source is allowed, and two wheels take the vertical
        // and horizontal distances
        let event = unsafe {
            sys::CGEventCreateScrollWheelEvent2(ptr::null_mut(), units, 2, vertical, horizontal, 0)
        };
        Self(NonNull::new(event).expect("CoreGraphics creates scroll events"))
    }

    /// Creates an event as `new` does, then marks it continuous or not.
    fn marked(units: sys::CGScrollEventUnit, distance: (i32, i32), continuous: bool) -> Self {
        let event = Self::new(units, distance);
        // SAFETY: The event is live
        unsafe {
            sys::CGEventSetIntegerValueField(
                event.0.as_ptr(),
                sys::kCGScrollWheelEventIsContinuous,
                i64::from(continuous),
            );
        }
        event
    }

    fn integer(&self, field: sys::CGEventField) -> i64 {
        // SAFETY: The event is live
        unsafe { sys::CGEventGetIntegerValueField(self.0.as_ptr(), field) }
    }

    fn double(&self, field: sys::CGEventField) -> f64 {
        // SAFETY: The event is live
        unsafe { sys::CGEventGetDoubleValueField(self.0.as_ptr(), field) }
    }

    /// Reads the distance along `axis` from the fields themselves.
    fn delta(&self, axis: Axis) -> Delta {
        let (line, fixed, point) = match axis {
            Axis::Vertical => (
                sys::kCGScrollWheelEventDeltaAxis1,
                sys::kCGScrollWheelEventFixedPtDeltaAxis1,
                sys::kCGScrollWheelEventPointDeltaAxis1,
            ),
            Axis::Horizontal => (
                sys::kCGScrollWheelEventDeltaAxis2,
                sys::kCGScrollWheelEventFixedPtDeltaAxis2,
                sys::kCGScrollWheelEventPointDeltaAxis2,
            ),
        };
        Delta {
            line: self.integer(line),
            fixed: self.double(fixed),
            point: self.integer(point),
            hid: None,
        }
    }

    fn snapshot(&self) -> Snapshot {
        Snapshot {
            vertical: self.delta(Axis::Vertical),
            horizontal: self.delta(Axis::Horizontal),
            continuous: self.integer(sys::kCGScrollWheelEventIsContinuous),
            phases: (
                self.integer(sys::kCGScrollWheelEventScrollPhase),
                self.integer(sys::kCGScrollWheelEventMomentumPhase),
            ),
        }
    }

    /// Sends the event through the callback of a tap that applies
    /// `reverser`, and returns its fields afterwards.
    fn tap(&self, reverser: Reverser) -> Snapshot {
        let tap = Tap {
            reverser,
            registry: Registry::default(),
            port: OnceCell::new(),
        };
        // SAFETY: `tap` and the event outlive the call
        let returned = unsafe {
            callback(
                ptr::null_mut(),
                sys::kCGEventScrollWheel,
                self.0.as_ptr(),
                ptr::from_ref(&tap).cast_mut().cast::<c_void>(),
            )
        };
        assert_eq!(returned, self.0.as_ptr(), "the tap passes the event on");
        self.snapshot()
    }

    fn scroll_event(&self) -> ScrollEvent {
        // SAFETY: The event outlives the result, which the test drops first
        unsafe { ScrollEvent::from_raw(self.0.as_ptr()) }.expect("the event is not null")
    }
}

impl Drop for Created {
    fn drop(&mut self) {
        // SAFETY: `self` owns the event
        unsafe { sys::CFRelease(self.0.as_ptr().cast_const().cast()) }
    }
}

/// Every field of a scroll event that the tap reads or writes
#[derive(Debug, PartialEq)]
struct Snapshot {
    vertical: Delta,
    horizontal: Delta,
    continuous: i64,
    phases: (i64, i64),
}

impl Snapshot {
    fn negated(self) -> Self {
        let negate = |delta: Delta| Delta {
            line: -delta.line,
            fixed: -delta.fixed,
            point: -delta.point,
            hid: None,
        };
        Self {
            vertical: negate(self.vertical),
            horizontal: negate(self.horizontal),
            ..self
        }
    }
}

/// Reverser that reverses the created events or not, scrolling `lines`
/// per wheel step
fn reverser(reverse: bool, lines: u8) -> Reverser {
    let devices = if reverse {
        Devices::Mouse
    } else {
        Devices::Trackpad
    };
    Reverser::default().devices(devices).lines(lines)
}

/// Returns the fields of the event that CoreGraphics creates for `lines`
/// whole lines along each axis that `distance` moves along, in its
/// direction, as a wheel without acceleration would send.
fn lines_like(distance: (i32, i32), lines: i32, continuous: bool) -> Snapshot {
    let (vertical, horizontal) = distance;
    Created::marked(
        LINE,
        (vertical.signum() * lines, horizontal.signum() * lines),
        continuous,
    )
    .snapshot()
}

#[test]
fn created_events_carry_no_hid_event() {
    let event = Created::new(LINE, (1, 0));
    assert!(event.scroll_event().hid().is_none());
}

#[test]
fn wheel_steps_scroll_fixed_lines() {
    let event = Created::marked(LINE, (1, 0), false);
    assert_eq!(
        event.tap(reverser(false, 3)),
        Snapshot {
            vertical: Delta {
                line: 3,
                fixed: 3.0,
                point: 30,
                hid: None,
            },
            horizontal: Delta::default(),
            continuous: 0,
            phases: (0, 0),
        }
    );
}

#[test]
fn reversed_wheel_steps_scroll_fixed_lines_back() {
    let event = Created::marked(LINE, (-5, 1), false);
    let snapshot = event.tap(reverser(true, 3));
    assert_eq!(
        (snapshot.vertical, snapshot.horizontal),
        (
            Delta {
                line: 3,
                fixed: 3.0,
                point: 30,
                hid: None,
            },
            Delta {
                line: -3,
                fixed: -3.0,
                point: -30,
                hid: None,
            },
        )
    );
}

#[test]
fn fractional_steps_scroll_whole_lines() {
    // Pixel events marked as not continuous have fractional line deltas
    let event = Created::marked(PIXEL, (-7, 4), false);
    let snapshot = event.tap(reverser(false, 1));
    assert_eq!(
        (snapshot.vertical.fixed, snapshot.horizontal.fixed),
        (-1.0, 1.0)
    );
    assert_eq!(snapshot, lines_like((-7, 4), 1, false));
}

#[test]
fn every_event_comes_out_as_expected() {
    let cases = DISTANCES.into_iter().flat_map(|(units, distances)| {
        distances.into_iter().flat_map(move |distance| {
            [false, true].into_iter().flat_map(move |continuous| {
                [0, 3].into_iter().flat_map(move |lines| {
                    [false, true]
                        .into_iter()
                        .map(move |reverse| (units, distance, continuous, lines, reverse))
                })
            })
        })
    });
    cases.for_each(|case @ (units, distance, continuous, lines, reverse)| {
        let event = Created::marked(units, distance, continuous);
        let before = event.snapshot();
        let stepped = if lines > 0 && !continuous {
            lines_like(distance, i32::from(lines), continuous)
        } else {
            before
        };
        let expected = if reverse { stepped.negated() } else { stepped };
        assert_eq!(event.tap(reverser(reverse, lines)), expected, "{case:?}");
    });
}

#[test]
fn hid_events_keep_the_wheel_distance_and_follow_reversal() {
    // SAFETY: A null allocator is the default one, and the result is a new
    // reference
    let hid = unsafe {
        HidEvent::from_owned(sys::IOHIDEventCreateScrollEvent(
            ptr::null(),
            0,
            2.0,
            -1.0,
            0.0,
            0,
        ))
    }
    .expect("IOKit creates scroll events");
    let distances = || {
        (
            hid.float(sys::kIOHIDEventFieldScrollY),
            hid.float(sys::kIOHIDEventFieldScrollX),
        )
    };
    let created = Created::marked(LINE, (1, -1), false);
    let event = created.scroll_event();
    let three = NonZeroU8::new(3);

    event.rewrite(
        Axis::Vertical,
        Some(&hid),
        Rewrite {
            lines: three,
            reverse: false,
        },
    );
    assert_eq!(distances(), (-1.0, 2.0));
    assert_eq!(created.delta(Axis::Vertical).fixed, 3.0);

    event.rewrite(
        Axis::Vertical,
        Some(&hid),
        Rewrite {
            lines: three,
            reverse: true,
        },
    );
    assert_eq!(distances(), (1.0, 2.0));
    assert_eq!(created.delta(Axis::Vertical).fixed, -3.0);

    event.rewrite(
        Axis::Horizontal,
        Some(&hid),
        Rewrite {
            lines: None,
            reverse: true,
        },
    );
    assert_eq!(distances(), (1.0, -2.0));
    assert_eq!(created.delta(Axis::Horizontal).line, 1);
}
