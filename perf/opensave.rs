// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

// Times opening and saving the show named by the environment variable SHOW,
// as the interface does: reading it and building the workspace and its saved
// text, and the draft, its text, and the atomic write of a save
use std::{
    fs,
    path::Path,
    time::{Duration, Instant},
};

use crate::{atomic::write_ordered, back::Workspace};

fn times(runs: u32, mut work: impl FnMut()) -> Vec<Duration> {
    (0..runs)
        .map(|_| {
            let start = Instant::now();
            work();
            start.elapsed()
        })
        .collect()
}

fn ms(list: &[Duration]) -> String {
    list.iter()
        .map(|time| format!("{:.2}", time.as_secs_f64() * 1000.0))
        .collect::<Vec<_>>()
        .join(" ")
}

#[test]
#[ignore = "timing"]
fn opening_and_saving_a_show() {
    let show = std::env::var("SHOW").expect("SHOW");
    let file = Path::new(&show);
    let directory = file.parent().expect("directory");
    let out = directory.join("saved.cinq.toml");
    let mut serial = 0;
    let open = times(20, || {
        let text = fs::read_to_string(file).expect("read");
        let workspace = Workspace::from_show(&text, directory).expect("show");
        std::hint::black_box(workspace.show(Some(directory)));
    });
    let workspace =
        Workspace::from_show(&fs::read_to_string(file).expect("read"), directory).expect("show");
    let save = times(20, || {
        serial += 1;
        let draft = workspace.draft();
        write_ordered(&out, &draft.show(Some(directory)), true, serial).expect("write");
    });
    println!("open_ms {}", ms(&open));
    println!("save_ms {}", ms(&save));
    extra(&workspace, directory);
}
