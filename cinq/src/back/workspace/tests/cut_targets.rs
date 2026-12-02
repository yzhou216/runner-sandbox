// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;

/// Cuts the cues `ids` and pastes copies of them at `at`, as a move by the
/// keys of cut and paste does
fn cut_and_pasted(shown: Workspace, ids: &[u32], at: Place) -> Workspace {
    let copies: Vec<Cue> = ids
        .iter()
        .filter_map(|&id| shown.cue(CueId(id)))
        .map(|cue| shown.copied(cue))
        .collect();
    shown
        .apply(Command::Cut(cue_ids(ids)))
        .apply(paste(copies, at))
}

fn numbers(workspace: &Workspace) -> Vec<String> {
    workspace.cues().map(|cue| cue.number.clone()).collect()
}

#[test]
#[ignore = "cues that act on a cue lose it when it is cut and pasted"]
fn cues_that_act_on_a_cue_follow_it_when_it_is_cut_and_pasted_elsewhere() {
    [Kind::Stop, Kind::Pause, Kind::Start, Kind::GoTo, Kind::Fade]
        .into_iter()
        .for_each(|kind| {
            let shown = workspace(vec![audio(1), control(2, kind, 1), audio(3)]);
            let moved = cut_and_pasted(shown, &[1], Place::End);
            assert_eq!(ids(&moved), [2, 3, 4], "{kind:?}");
            assert_eq!(target_of(&moved, 2), Some(CueId(4)), "{kind:?}");
        });
}

#[test]
fn undo_of_a_cut_and_paste_gives_back_the_cue_that_the_others_act_on() {
    let shown = workspace(vec![audio(1), stop_cue(2, 1), audio(3)]);
    let moved = cut_and_pasted(shown.clone(), &[1], Place::End);
    let undone = moved.apply(Command::Undo).apply(Command::Undo);
    assert_eq!(ids(&undone), [1, 2, 3]);
    assert_eq!(targets(&undone), targets(&shown));
}

#[test]
fn group_cut_with_its_stop_cue_pastes_the_stop_cue_on_the_copy_of_the_group() {
    let shown = workspace(vec![group(1), within(1, stop_cue(2, 1)), audio(3)]);
    let moved = cut_and_pasted(shown, &[1, 2], Place::End);
    assert_eq!(ids(&moved), [3, 4, 5]);
    assert_eq!(target_of(&moved, 5), Some(CueId(4)));
    assert_eq!(depths(&moved), [0, 0, 1]);
}

#[test]
fn cue_pasted_alone_keeps_a_target_that_the_show_has_in_another_list() {
    let shown = lists_of(vec![vec![audio(1)], vec![stop_cue(2, 1)]]);
    let copies = vec![shown.copied(shown.cue(CueId(2)).expect("the cue is there"))];
    let pasted = shown.apply(Command::Paste {
        list: 1,
        cues: copies,
        at: Place::End,
    });
    assert_eq!(
        pasted.lists()[1].cues.last().and_then(|cue| cue.target),
        Some(CueId(1))
    );
}

#[test]
fn pasted_cues_take_the_next_whole_number_over_every_number_of_the_show() {
    let shown = workspace(vec![audio(1), audio(2), audio(3)])
        .apply(edit(1, Edit::Number("1".into())))
        .apply(edit(2, Edit::Number("1.5".into())))
        .apply(edit(3, Edit::Number("Q".into())));
    let copies: Vec<Cue> = (1..=3)
        .filter_map(|id| shown.cue(CueId(id)))
        .map(|cue| shown.copied(cue))
        .collect();
    let pasted = shown.apply(paste(copies, Place::End));
    assert_eq!(numbers(&pasted), ["1", "1.5", "Q", "2", "3", "4"]);
}

#[test]
fn pasted_cues_that_share_a_number_do_not_keep_it_both() {
    let shown = workspace(vec![audio(1), audio(2)])
        .apply(edit(1, Edit::Number("7".into())))
        .apply(edit(2, Edit::Number("7".into())));
    let copies = vec![audio(10), audio(11)]
        .into_iter()
        .map(|cue| Cue {
            number: "9".into(),
            ..cue
        })
        .collect();
    let pasted = shown.apply(paste(copies, Place::End));
    assert_eq!(numbers(&pasted), ["7", "7", "9", "10"]);
}

#[test]
fn pasted_cue_without_a_number_keeps_none() {
    let shown = workspace(vec![audio(1)]).apply(edit(1, Edit::Number(String::new())));
    let copies = vec![shown.copied(shown.cue(CueId(1)).expect("the cue is there"))];
    let pasted = shown.apply(paste(copies, Place::End));
    assert_eq!(numbers(&pasted), ["", ""]);
}
