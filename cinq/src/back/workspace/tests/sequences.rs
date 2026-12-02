// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

mod checks;
mod commands;
mod dice;
mod replay;
mod show;

/// Returns what a seed does wrong, if anything, with the fewest commands
/// that do it, each as it is written
fn report(seed: u64, steps: usize) -> Option<String> {
    let commands = replay::commands(seed, steps);
    replay::verdict(&commands).err()?;
    let shrunk = replay::shrunk(commands);
    let error = replay::verdict(&shrunk).unwrap_err();
    let lines: Vec<String> = shrunk
        .iter()
        .map(|command| format!("{command:?}").chars().take(500).collect())
        .collect();
    Some(format!(
        "seed {seed}: {error}\nfewest commands, {}:\n{}",
        shrunk.len(),
        lines.join("\n")
    ))
}

#[test]
fn long_random_sequences_keep_the_show_whole() {
    let reports: Vec<String> = (1..=8).filter_map(|seed| report(seed, 500)).collect();
    assert!(reports.is_empty(), "{}", reports.join("\n\n"));
}

#[test]
#[ignore = "sweeps many seeds, set CINQ_SEEDS to the count"]
fn many_random_sequences_keep_the_show_whole() {
    let count: u64 = std::env::var("CINQ_SEEDS")
        .ok()
        .and_then(|text| text.parse().ok())
        .unwrap_or(100);
    let reports: Vec<String> = (1000..1000 + count)
        .filter_map(|seed| report(seed, 600))
        .collect();
    assert!(reports.is_empty(), "{}", reports.join("\n\n"));
}
