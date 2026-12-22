// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of the watch over the files of a large show

use std::{
    fs,
    hint::black_box,
    path::Path,
    sync::Arc,
    time::{Duration, Instant},
};

use super::{LOOK_WAIT, LOOKING, Watch, looked};
use crate::{back::Stamp, survive, testing::temporary};

fn best(rounds: u32, mut work: impl FnMut() -> Duration) -> Duration {
    (0..rounds).map(|_| work()).min().unwrap_or_default()
}

fn files(directory: &Path, count: usize) -> Arc<[Watch]> {
    (0..count)
        .map(|index| {
            let path = directory.join(format!("sound{index}.wav"));
            fs::write(&path, b"RIFF").expect("written");
            Watch {
                seen: Stamp::of(&path),
                path,
            }
        })
        .collect()
}

/// Look at one file on a thread of its own, as the watch did before
fn looked_alone(file: &Watch) -> bool {
    let seen = file.clone();
    LOOKING
        .answered(file.path.clone(), LOOK_WAIT, "file look", move || {
            survive::survived("media file watch", || Watch::changed(&seen)).unwrap_or(false)
        })
        .unwrap_or(false)
}

#[test]
#[ignore = "timing"]
fn perf_watch_pass_over_files() {
    let directory = temporary();
    let report: String = [1_000, 5_000]
        .into_iter()
        .map(|count| {
            let files = files(directory.path(), count);
            let threaded = best(5, || {
                let began = Instant::now();
                black_box(files.iter().any(looked_alone));
                began.elapsed()
            });
            let helper = best(5, || {
                let began = Instant::now();
                black_box(looked(&LOOKING, &files, LOOK_WAIT, Watch::changed));
                began.elapsed()
            });
            let direct = best(5, || {
                let began = Instant::now();
                black_box(files.iter().any(Watch::changed));
                began.elapsed()
            });
            format!(
                "PERF watch {count} files (tip): pass with a thread for each look \
                 {threaded:?}, with one helper for the pass {helper:?}, on the watch \
                 thread {direct:?}\n"
            )
        })
        .collect();
    eprintln!("\n{report}");
}
