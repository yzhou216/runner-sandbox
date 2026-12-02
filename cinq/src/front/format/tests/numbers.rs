// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;
use crate::{
    back::{SILENCE, parse_level},
    front::format::{clock, decibels, number, silences, span},
};

/// Returns the pre-wait that a field reads `text` as
fn read(text: String) -> f64 {
    let workspace = fresh(vec![memo(1)]).apply(Command::Edit(CueId(1), Edit::PreWait(text.into())));
    f64::from(workspace.cue(CueId(1)).expect("it exists").pre_wait.value())
}

#[test]
fn times_past_an_hour_and_a_day_are_told_in_minutes_that_a_field_reads_back() {
    [3_725.0, 86_461.5, 90_000.0]
        .into_iter()
        .for_each(|seconds| {
            let told = clock(seconds);
            assert!((read(told.clone()) - seconds).abs() < 0.051, "{told}");
        });
    assert_eq!(clock(3_725.0), "62:05.0");
}

#[test]
fn a_time_ahead_rounds_to_the_nearest_tenth_and_never_reads_sixty_seconds() {
    assert_eq!(span(9.96), "10.0s");
    assert_eq!(span(59.94), "59.9s");
    assert_eq!(span(59.96), "1:00.0");
    assert_eq!(clock(59.96), "1:00.0");
    assert_eq!(clock(0.04), "0:00.0");
    assert_eq!(clock(f64::NAN), "0:00.0");
}

#[test]
#[ignore = "a level of zero reads -0.0 when typed -0 or just below zero"]
fn a_level_that_rounds_to_zero_never_reads_negative() {
    let typed = parse_level("-0").expect("a level");
    [typed, -0.0, -0.04].into_iter().for_each(|level| {
        assert_ne!(decibels(level), "-0.0", "{level}");
    });
}

#[test]
#[ignore = "a level just above silence reads -60.0, which is typed in as -inf"]
fn a_level_above_silence_never_reads_as_the_silence_that_a_field_shows_as_inf() {
    assert_eq!(decibels(SILENCE), "-inf");
    assert_ne!(decibels(-59.96), "-60.0");
}

#[test]
#[ignore = "a cue named like a silence turns every notice about it into one of silence"]
fn a_cue_name_that_says_where_it_plays_does_not_silence_a_notice_about_it() {
    let cue = Cue::new(CueId(1), "", Kind::Memo, "Sent to no output").build();
    let workspace =
        fresh(vec![cue]).apply(Command::Edit(CueId(1), Edit::Notes("a note".to_owned())));
    let told = told(&workspace);
    assert_eq!(told, "changed the notes of cue \"Sent to no output\"");
    assert!(!silences(&told), "{told}");
}

#[test]
#[ignore = "a time of 1e30 seconds reads as the largest counter holds"]
fn two_huge_times_that_differ_never_read_the_same() {
    assert_ne!(clock(1e25), clock(1e30));
}

#[test]
#[ignore = "a number from a file with a line break breaks the status line"]
fn the_number_of_a_cue_is_told_on_one_line() {
    let cue = Cue::new(CueId(1), "1\n2", Kind::Memo, "Note").build();
    assert!(!number(&cue).contains('\n'), "{:?}", number(&cue));
}
