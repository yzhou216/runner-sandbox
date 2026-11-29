// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Running blocking work off the interface thread

use std::thread;

use iced::{
    Task,
    futures::{
        Stream, StreamExt,
        channel::{
            mpsc::{self, UnboundedReceiver, UnboundedSender},
            oneshot,
        },
    },
};

/// Most items that one batch of [`ready_together`] holds
const BATCH: usize = 4096;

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
/// sent, with every item that is ready at the moment together in one `Vec`.
/// The task ends when `work` and every clone of the sender that it made
/// have been dropped, or when the program closes.
pub(super) fn streamed_from_own_thread<T: Send + 'static>(
    work: impl FnOnce(UnboundedSender<T>) + Send + 'static,
) -> Task<Vec<T>> {
    Task::future(async move {
        let (sender, receiver) = mpsc::unbounded();
        thread::spawn(move || work(sender));
        ready_together(receiver)
    })
    .then(Task::stream)
}

/// Returns the items of `receiver` in batches, where a batch holds every
/// item that is ready when the stream is polled, up to a limit, and waits
/// for none that is not.  An item that comes late arrives alone, as soon as
/// it comes, and the stream ends after the last item.  Each batch is one
/// message to the interface, which draws once for it.
fn ready_together<T>(receiver: UnboundedReceiver<T>) -> impl Stream<Item = Vec<T>> {
    receiver.ready_chunks(BATCH)
}

#[cfg(test)]
mod tests {
    use iced::futures::executor::block_on;

    use super::*;

    #[test]
    fn items_ready_before_the_first_poll_arrive_in_one_batch() {
        let (sender, receiver) = mpsc::unbounded();
        (0..1000).for_each(|item| sender.unbounded_send(item).expect("the receiver is held"));
        drop(sender);
        let batches = block_on(ready_together(receiver).collect::<Vec<_>>());
        assert_eq!(batches, vec![(0..1000).collect::<Vec<_>>()]);
    }

    #[test]
    fn item_that_comes_late_arrives_alone_after_the_ready_ones() {
        let (sender, receiver) = mpsc::unbounded();
        sender.unbounded_send(1).expect("the receiver is held");
        let mut batches = ready_together(receiver);
        assert_eq!(block_on(batches.next()), Some(vec![1]));
        sender.unbounded_send(2).expect("the receiver is held");
        assert_eq!(block_on(batches.next()), Some(vec![2]));
        drop(sender);
        assert_eq!(block_on(batches.next()), None);
    }
}
