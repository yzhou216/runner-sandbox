// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Columns of the cue list, with the text of each

pub(super) mod states;

use itertools::Itertools;
use strum::{IntoStaticStr, VariantArray};

#[cfg(test)]
use super::texts::Texts;
use crate::{
    back::{Cue, Groups, Workspace, one_line},
    front::view::format,
};
#[cfg(test)]
pub(super) use states::counted;
pub(super) use states::{Look, counted_with, shown_lines};

#[cfg(test)]
thread_local! {
    /// Texts that this thread has worked out, which a test counts to see that
    /// a view works out each once
    pub(super) static TEXTS: std::cell::Cell<usize> = const { std::cell::Cell::new(0) };
}

#[derive(Clone, Copy, PartialEq, Eq, VariantArray, IntoStaticStr)]
pub(super) enum Column {
    #[strum(serialize = "#")]
    Number,
    Type,
    Name,
    Target,
    Pre,
    Action,
    Post,
    Then,
    State,
}

impl Column {
    /// Columns that give way in turn, the first to go first, when the list
    /// is too narrow to leave a name room to be read.  The Action column goes
    /// last, so that the State column can keep a word of its states and the
    /// name its least beside the number.
    pub(super) const YIELDING: [Column; 6] = [
        Column::Post,
        Column::Pre,
        Column::Then,
        Column::Type,
        Column::Target,
        Column::Action,
    ];

    pub(super) fn title(self) -> &'static str {
        self.into()
    }

    pub(super) fn text(self, workspace: &Workspace, groups: &Groups, cue: &Cue) -> String {
        #[cfg(test)]
        TEXTS.with(|texts| texts.set(texts.get() + 1));
        match self {
            Column::Number => cue.number.clone(),
            Column::Type => cue.kind.to_string(),
            Column::Name => one_line(&cue.name),
            Column::Target => format::target(workspace, groups, cue),
            Column::Pre => format::wait(cue.pre_wait.value().into()),
            Column::Action => format::action(groups, cue),
            // Cue in a group goes on to no cue and ignores its post-wait
            Column::Post | Column::Then if groups.group_of(cue.id).is_some() => String::new(),
            Column::Post => format::post_wait(cue),
            Column::Then => format::advance(cue.advance).to_owned(),
            Column::State => {
                // Column has a fixed width, so that no output failing changes it
                let look = Look::default().with_next(groups.list().standby == Some(cue.id));
                shown_lines(workspace, groups, cue, look)
                    .into_iter()
                    .map(|(line, _)| line)
                    .join("\n")
            }
        }
    }

    /// Returns whether the list shows the column at all, as [`Texts::shown`]
    /// tells, which the tests ask of a column and a list
    #[cfg(test)]
    pub(super) fn shown(self, workspace: &Workspace, groups: &Groups) -> bool {
        Texts::of(workspace, groups).shown(self)
    }

    /// Returns the width of the column, as [`Texts::width`] tells, which the
    /// tests ask of a column and a list
    #[cfg(test)]
    pub(super) fn width(self, workspace: &Workspace, groups: &Groups) -> Option<f32> {
        Texts::of(workspace, groups).width(self)
    }
}
