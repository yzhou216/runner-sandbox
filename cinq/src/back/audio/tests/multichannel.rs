// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Probe of how sound files of more than two channels behave in kira, run by
//! hand on GNU/Linux against the files that `CINQ_MULTICHANNEL` names a
//! directory of

use std::{env, fs, path::Path, thread, time::Duration};

use kira::{Tween, sound::streaming::StreamingSoundData};

use super::mock_manager;
use crate::back::audio::probe;

/// Clock ticks a second of the times that the kernel counts threads in
const TICKS: f64 = 100.0;

/// Returns the seconds of processor time of each thread of this process that
/// has used any, with the name of the thread
fn busy() -> Vec<(String, f64)> {
    fs::read_dir("/proc/self/task")
        .expect("the threads of the process are listed")
        .flatten()
        .filter_map(|entry| {
            let stat = fs::read_to_string(entry.path().join("stat")).ok()?;
            let rest = stat
                .rsplit_once(')')?
                .1
                .split_whitespace()
                .collect::<Vec<_>>();
            let ticks = rest.get(11)?.parse::<f64>().ok()? + rest.get(12)?.parse::<f64>().ok()?;
            Some((
                entry.file_name().to_string_lossy().into_owned(),
                ticks / TICKS,
            ))
        })
        .collect()
}

/// Returns the processor seconds that threads used between `before` and now
fn spent(before: &[(String, f64)]) -> Vec<(String, f64)> {
    busy()
        .into_iter()
        .map(|(thread, now)| {
            let was = before
                .iter()
                .find(|(name, _)| *name == thread)
                .map_or(0.0, |(_, was)| *was);
            (thread, now - was)
        })
        .filter(|(_, used)| *used > 0.05)
        .collect()
}

fn play(file: &Path) -> String {
    let said = probe(file).map_or_else(
        |reason| format!("refused: {reason}"),
        |_| "accepted".to_owned(),
    );
    let data = match StreamingSoundData::from_file(file) {
        Ok(data) => data,
        Err(error) => return format!("{said}; kira does not open it: {error}"),
    };
    let mut manager = mock_manager(44_100, 441);
    let before = busy();
    let mut sound = match manager.play(data) {
        Ok(sound) => sound,
        Err(error) => return format!("{said}; kira does not play it: {error}"),
    };
    thread::sleep(Duration::from_secs(3));
    let state = sound.state();
    let playing = spent(&before);
    sound.stop(Tween::default());
    let backend = manager.backend_mut();
    backend.on_start_processing();
    backend.process();
    thread::sleep(Duration::from_secs(1));
    let before_let_go = busy();
    thread::sleep(Duration::from_secs(2));
    format!(
        "{said}; state {state:?}; cpu in 3 s of playing {playing:.2?}; cpu in 2 s after stop {:.2?}",
        spent(&before_let_go)
    )
}

#[test]
#[ignore = "run by hand against the files of CINQ_MULTICHANNEL"]
fn probe_files_of_many_channels() {
    let directory = env::var("CINQ_MULTICHANNEL").expect("CINQ_MULTICHANNEL names a directory");
    let mut files = fs::read_dir(directory)
        .expect("the directory lists")
        .flatten()
        .map(|entry| entry.path())
        .collect::<Vec<_>>();
    files.sort();
    files.iter().for_each(|file| {
        println!(
            "RESULT {}: {}",
            file.file_name().unwrap().to_string_lossy(),
            play(file)
        );
    });
}
