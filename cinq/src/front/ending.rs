// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Ending on a signal

#[cfg(all(test, unix))]
mod tests;

use super::config;

pub fn handle() {
    config::guard();
}
