// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Running blocking work off the interface thread

use std::thread;

use iced::{
    Task,
    futures::channel::{
        mpsc::{self, UnboundedSender},
        oneshot,
    },
};

/// Runs blocking `work` on a thread of its own once iced runs the task: off
/// the interface thread, where GO and Panic must never wait, and off the
/// workers of iced's executor, which keep the clock ticking.  The task gives
/// what the work returns, or nothing when the program closes first.
pub(super) fn on_own_thread<T: Send + 'static>(
    work: impl FnOnce() -> T + Send + 'static,
) -> Task<T> {
    Task::future(async move {
        let (sender, receiver) = oneshot::channel();
        thread::spawn(move || {
            // Receiver has gone only when the program is closing
            let _ = sender.send(work());
        });
        receiver.await.ok()
    })
    .and_then(Task::done)
}

/// Runs blocking `work` on a thread of its own once iced runs the task, as
/// [`on_own_thread`] does, and gives each item that `work` sends, as it is
/// sent.  The task ends when `work` and every clone of the sender that it
/// made have been dropped, or when the program closes.
pub(super) fn streamed_from_own_thread<T: Send + 'static>(
    work: impl FnOnce(UnboundedSender<T>) + Send + 'static,
) -> Task<T> {
    Task::future(async move {
        let (sender, receiver) = mpsc::unbounded();
        thread::spawn(move || work(sender));
        receiver
    })
    .then(Task::stream)
}
