// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use strum::VariantArray;

use super::{super::*, dice::Dice};
use crate::back::{Advance, Edit};

const WORDS: [&str; 5] = ["", "Storm", "Rain \"a\"", "x\ny", "  "];
const TIMES: [f32; 6] = [0.0, 0.025, 0.5, 1.0, 3.0, 12.0];

fn ids(workspace: &Workspace, dice: &mut Dice) -> Vec<CueId> {
    let all: Vec<CueId> = workspace.cues().map(|cue| cue.id).collect();
    (0..=dice.below(3))
        .map(|_| {
            if dice.chance(5) || all.is_empty() {
                CueId(999)
            } else {
                dice.pick(&all)
            }
        })
        .collect()
}

fn place(workspace: &Workspace, dice: &mut Dice, list: usize) -> Place {
    let ids: Vec<CueId> = workspace.lists()[list]
        .cues
        .iter()
        .map(|cue| cue.id)
        .collect();
    match dice.below(3) {
        0 if !ids.is_empty() => Place::After(dice.pick(&ids)),
        1 if !ids.is_empty() => Place::Before(dice.pick(&ids)),
        _ => Place::End,
    }
}

fn edit(workspace: &Workspace, dice: &mut Dice, id: CueId) -> Edit {
    match dice.below(12) {
        0 => Edit::Name(dice.pick(&WORDS).to_owned()),
        1 => Edit::Number(dice.pick(&WORDS).to_owned()),
        2 => Edit::Level(-60.0 + dice.below(70) as f32),
        3 => Edit::Advance(dice.pick(Advance::VARIANTS)),
        4 => Edit::PreWait(dice.pick(&TIMES).into()),
        5 => Edit::PostWait(dice.pick(&TIMES).into()),
        6 => Edit::Duration(dice.pick(&TIMES).into()),
        7 => Edit::Loop(dice.chance(50)),
        8 => Edit::StopTarget(dice.chance(50)),
        9 => Edit::Notes(dice.pick(&WORDS).to_owned()),
        _ => Edit::Target(
            workspace
                .cue(id)
                .filter(|cue| cue.kind.has_target())
                .and(ids(workspace, dice).first().copied()),
        ),
    }
}

/// Returns the next random command, taking the cues of a copy or a cut for
/// the clipboard as the interface does
pub(super) fn command(workspace: &Workspace, dice: &mut Dice, clipboard: &mut Vec<Cue>) -> Command {
    let list = dice.below(workspace.lists().len());
    let id = ids(workspace, dice)[0];
    let chosen = ids(workspace, dice);
    let taken = |chosen: &[CueId], clipboard: &mut Vec<Cue>| {
        *clipboard = workspace
            .lists()
            .iter()
            .flat_map(|list| list.with_members(chosen))
            .filter_map(|id| workspace.cue(id).cloned())
            .collect();
    };
    match dice.below(100) {
        0..=11 => Command::Add {
            list,
            kind: dice.pick(Kind::VARIANTS),
            at: place(workspace, dice, list),
            count: 1 + dice.below(3),
        },
        12..=14 => Command::Delete(chosen),
        15..=17 => {
            taken(&chosen, clipboard);
            Command::Cut(chosen)
        }
        18..=20 => {
            taken(&chosen, clipboard);
            Command::Tick(0.0)
        }
        21..=27 => Command::Paste {
            list,
            cues: clipboard.clone(),
            at: place(workspace, dice, list),
        },
        28..=35 => Command::Move {
            cue: id,
            by: dice.below(9) as isize - 4,
        },
        36..=42 => Command::Indent(chosen),
        43..=48 => Command::Outdent(chosen),
        49..=50 => Command::Collapse {
            cues: chosen,
            collapsed: dice.chance(50),
        },
        51..=63 => Command::Edit(id, edit(workspace, dice, id)),
        64 => Command::EndRun,
        65..=70 => Command::Go { list },
        71..=77 => Command::Tick(f64::from(dice.pick(&TIMES))),
        78..=79 => Command::Stop(id),
        80 => Command::Panic,
        81..=82 => Command::Pause(dice.chance(50)),
        83 => Command::Hold(id),
        84 => Command::Resume(id),
        85 => Command::GoTo(id),
        86..=87 => Command::Standby {
            list,
            cue: dice.chance(80).then_some(id),
        },
        88..=89 => Command::Start(id),
        90..=94 => Command::Undo,
        _ => Command::Redo,
    }
}
