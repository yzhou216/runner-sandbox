// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Policy that decides which scroll events to reverse, and how far wheel
//! steps scroll.

mod axis;
mod delta;
mod device;
mod rewrite;
mod settings;

use std::{fmt, num::NonZeroU8};

pub use self::{
    axis::{Axes, Axis},
    delta::Delta,
    device::{Device, Devices},
    rewrite::Rewrite,
    settings::Settings,
};

/// Which scroll events to reverse, and how many lines a wheel step scrolls,
/// built by chaining setters
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Reverser {
    devices: Devices,
    axes: Axes,
    lines: u8,
    verbose: bool,
}

impl Reverser {
    pub fn devices(self, devices: Devices) -> Self {
        Self { devices, ..self }
    }

    pub fn axes(self, axes: Axes) -> Self {
        Self { axes, ..self }
    }

    /// Sets the lines that each wheel step scrolls in place of its
    /// accelerated distance, where 0 keeps the acceleration.
    pub fn lines(self, lines: u8) -> Self {
        Self { lines, ..self }
    }

    pub fn verbose(self, verbose: bool) -> Self {
        Self { verbose, ..self }
    }

    /// Applies the settings that one source gives, keeping the others.
    pub fn with(self, settings: Settings) -> Self {
        let Settings {
            device,
            axis,
            lines,
            verbose,
        } = settings;
        Self {
            devices: device.unwrap_or(self.devices),
            axes: axis.unwrap_or(self.axes),
            lines: lines.unwrap_or(self.lines),
            verbose: verbose.unwrap_or(self.verbose),
        }
    }

    pub fn is_verbose(&self) -> bool {
        self.verbose
    }

    /// Returns how to rewrite a scroll event from `device` along each axis
    /// that changes.
    ///
    /// Only events that are not `continuous`, which wheels send in steps of
    /// whole lines, scroll a fixed number of lines.  Trackpads and the Magic
    /// Mouse send continuous events, so the device selection only decides
    /// the reversal.
    pub fn rewrites(
        &self,
        device: Device,
        continuous: bool,
    ) -> impl Iterator<Item = (Axis, Rewrite)> {
        let Self {
            devices,
            axes,
            lines,
            ..
        } = *self;
        let lines = NonZeroU8::new(lines).filter(|_| !continuous);
        Axis::ALL.into_iter().filter_map(move |axis| {
            let rewrite = Rewrite {
                lines,
                reverse: devices.contains(device) && axes.contains(axis),
            };
            (!rewrite.is_identity()).then_some((axis, rewrite))
        })
    }
}

impl fmt::Display for Reverser {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            f,
            "{} scrolling on {}",
            self.devices.summary(),
            self.axes.summary()
        )?;
        NonZeroU8::new(self.lines).map_or(Ok(()), |lines| {
            write!(
                f,
                ", and scrolling {lines} {} per wheel step",
                rewrite::noun(lines)
            )
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const THREE: NonZeroU8 = NonZeroU8::new(3).unwrap();

    fn rewrites(reverser: Reverser, device: Device, continuous: bool) -> Vec<(Axis, Rewrite)> {
        reverser.rewrites(device, continuous).collect()
    }

    /// Returns the axes reversed for a continuous event, which keeps its
    /// distance.
    fn reversed(reverser: Reverser, device: Device) -> Vec<Axis> {
        reverser
            .rewrites(device, true)
            .map(|(axis, rewrite)| {
                assert_eq!(rewrite.lines, None);
                axis
            })
            .collect()
    }

    #[test]
    fn default_reverses_the_trackpad_on_both_axes() {
        let reverser = Reverser::default();
        assert_eq!(reversed(reverser, Device::Trackpad), Axis::ALL);
        assert_eq!(reversed(reverser, Device::Mouse), []);
    }

    #[test]
    fn default_keeps_scroll_acceleration() {
        assert_eq!(rewrites(Reverser::default(), Device::Mouse, false), []);
    }

    #[test]
    fn selection_limits_devices_and_axes() {
        let reverser = Reverser::default()
            .devices(Devices::Mouse)
            .axes(Axes::Horizontal);
        assert_eq!(reversed(reverser, Device::Mouse), [Axis::Horizontal]);
        assert_eq!(reversed(reverser, Device::Trackpad), []);
    }

    #[test]
    fn wheel_steps_scroll_fixed_lines_on_both_axes() {
        let reverser = Reverser::default()
            .devices(Devices::Trackpad)
            .axes(Axes::Vertical)
            .lines(3);
        let fixed = Rewrite {
            lines: Some(THREE),
            reverse: false,
        };
        // Device selection and axis selection only decide the reversal
        [Device::Mouse, Device::Trackpad]
            .into_iter()
            .for_each(|device| {
                assert_eq!(
                    rewrites(reverser, device, false),
                    [
                        (
                            Axis::Vertical,
                            Rewrite {
                                reverse: device == Device::Trackpad,
                                ..fixed
                            }
                        ),
                        (Axis::Horizontal, fixed),
                    ]
                );
            });
    }

    #[test]
    fn continuous_events_keep_their_distance() {
        let reverser = Reverser::default().lines(3);
        assert_eq!(reversed(reverser, Device::Trackpad), Axis::ALL);
        assert_eq!(rewrites(reverser, Device::Mouse, true), []);
    }

    #[test]
    fn reversed_wheel_steps_scroll_fixed_lines() {
        let both = Rewrite {
            lines: Some(THREE),
            reverse: true,
        };
        assert_eq!(
            rewrites(
                Reverser::default().devices(Devices::Mouse).lines(3),
                Device::Mouse,
                false
            ),
            [(Axis::Vertical, both), (Axis::Horizontal, both)]
        );
    }

    #[test]
    fn zero_lines_keep_scroll_acceleration() {
        let reverser = Reverser::default().lines(3).lines(0);
        assert_eq!(reverser, Reverser::default());
    }

    #[test]
    fn later_settings_override_earlier_ones() {
        let file = Settings {
            device: Some(Devices::All),
            axis: Some(Axes::Vertical),
            lines: Some(3),
            verbose: None,
        };
        let arguments = Settings {
            device: Some(Devices::Mouse),
            lines: Some(0),
            ..Settings::default()
        };
        assert_eq!(
            Reverser::default().with(file).with(arguments),
            Reverser::default()
                .devices(Devices::Mouse)
                .axes(Axes::Vertical)
        );
    }

    #[test]
    fn empty_settings_change_nothing() {
        let earlier = Reverser::default()
            .devices(Devices::All)
            .lines(5)
            .verbose(true);
        assert_eq!(earlier.with(Settings::default()), earlier);
    }

    #[test]
    fn summary_names_devices_axes_and_lines() {
        assert_eq!(
            Reverser::default().to_string(),
            "trackpad scrolling on both axes"
        );
        assert_eq!(
            Reverser::default()
                .devices(Devices::All)
                .axes(Axes::Vertical)
                .to_string(),
            "mouse and trackpad scrolling on the vertical axis"
        );
        assert_eq!(
            Reverser::default().lines(3).to_string(),
            "trackpad scrolling on both axes, and scrolling 3 lines per wheel step"
        );
        assert_eq!(
            Reverser::default().lines(1).to_string(),
            "trackpad scrolling on both axes, and scrolling 1 line per wheel step"
        );
    }
}
