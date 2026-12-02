// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

mod checks;
mod commands;
mod dice;
mod replay;
mod show;

/// Runs the commands of a seed, and on a failure panics with the fewest
/// commands that fail, each as it is written
fn run(seed: u64, steps: usize) {
    let commands = replay::commands(seed, steps);
    if let Err(error) = replay::verdict(&commands) {
        let shrunk = replay::shrunk(commands);
        let lines: Vec<String> = shrunk
            .iter()
            .map(|command| format!("{command:?}"))
            .collect();
        panic!(
            "seed {seed}: {error}\nfewest commands, {}:\n{}",
            shrunk.len(),
            lines.join("\n")
        );
    }
}

#[test]
fn long_random_sequences_keep_the_show_whole() {
    (1..=8).for_each(|seed| run(seed, 500));
}

#[test]
#[ignore = "sweeps many seeds, set CINQ_SEEDS to the count"]
fn many_random_sequences_keep_the_show_whole() {
    let count: u64 = std::env::var("CINQ_SEEDS")
        .ok()
        .and_then(|text| text.parse().ok())
        .unwrap_or(100);
    (1000..1000 + count).for_each(|seed| {
        let commands = replay::commands(seed, 600);
        if let Err(error) = replay::verdict(&commands) {
            let shrunk = replay::shrunk(commands);
            eprintln!("seed {seed}: {error}\nfewest commands, {}:", shrunk.len());
            shrunk.iter().for_each(|command| eprintln!("{command:?}"));
        }
    });
}
