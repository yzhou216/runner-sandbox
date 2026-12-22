// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway timings of the watch over the files of a large show

use std::{fs, time::Instant};

use super::{LOOK_WAIT, LOOKING, Watch, looked};
use crate::{back::Stamp, testing::temporary};

#[test]
#[ignore = "timing"]
fn perf_watch_pass_over_files() {
    let directory = temporary();
    let report: String = [1_000, 5_000]
        .into_iter()
        .map(|count| {
            let files: Vec<Watch> = (0..count)
                .map(|index| {
                    let path = directory.path().join(format!("sound{index}.wav"));
                    fs::write(&path, b"RIFF").expect("written");
                    Watch {
                        seen: Stamp::of(&path),
                        path,
                    }
                })
                .collect();
            let began = Instant::now();
            let differs = files
                .iter()
                .any(|file| looked(&LOOKING, file, LOOK_WAIT, Watch::changed));
            let threaded = began.elapsed();
            let began = Instant::now();
            let direct_differs = files.iter().any(Watch::changed);
            let direct = began.elapsed();
            format!(
                "PERF watch {count} files: pass with a thread for each look {threaded:?}, \
                 without threads {direct:?} ({differs} {direct_differs})\n"
            )
        })
        .collect();
    eprintln!("\n{report}");
}
