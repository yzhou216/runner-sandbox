// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Handling of a single scroll event.

use super::Tap;
use crate::{
    macos::{event::ScrollEvent, hid::HidEvent},
    reverser::{Axis, Device},
};

impl Tap {
    /// Reverses `event` along the selected axes if it comes from a selected
    /// device, and fixes the lines of a wheel step if that is set.
    pub(super) fn handle(&self, event: &ScrollEvent) {
        let hid = event.hid();
        let sender = hid.as_ref().and_then(HidEvent::sender);
        let device = sender
            .and_then(|sender| self.registry.device(sender))
            .unwrap_or_else(|| Device::from_phases(event.phases()));
        let continuous = event.is_continuous();
        if self.reverser.is_verbose() {
            self.trace(event, device, sender, continuous);
        }
        self.reverser
            .rewrites(device, continuous)
            .for_each(|(axis, rewrite)| event.rewrite(axis, hid.as_ref(), rewrite));
    }

    fn trace(&self, event: &ScrollEvent, device: Device, sender: Option<u64>, continuous: bool) {
        let (scroll, momentum) = event.phases();
        let rewrites = self
            .reverser
            .rewrites(device, continuous)
            .map(|(axis, rewrite)| format!("{axis} ({rewrite})"))
            .collect::<Vec<_>>();
        log!(
            "{device} scroll from {}: {} px vertical, {} px horizontal, {}, phases {scroll}/{momentum}, rewriting {}",
            sender.map_or_else(
                || "an unknown sender".to_owned(),
                |sender| format!("sender {sender:#x}")
            ),
            event.points(Axis::Vertical),
            event.points(Axis::Horizontal),
            if continuous { "continuous" } else { "in lines" },
            if rewrites.is_empty() {
                "nothing".to_owned()
            } else {
                rewrites.join(" and ")
            },
        );
    }
}
