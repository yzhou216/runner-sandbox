// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Names of the options of a list, made as they are shown

use std::borrow::Cow;

use crate::front::view::widest;

pub(super) enum Names<'a> {
    Listed(Vec<String>),
    /// Names made on demand, so that a long list costs nothing until its
    /// menu opens or its chosen name is drawn, with the width of the widest
    /// given by the caller, who can tell it without making the names
    Made {
        len: usize,
        widest: usize,
        make: Box<dyn Fn(usize) -> String + 'a>,
    },
}

impl Names<'_> {
    pub(super) fn len(&self) -> usize {
        match self {
            Self::Listed(names) => names.len(),
            Self::Made { len, .. } => *len,
        }
    }

    pub(super) fn is_empty(&self) -> bool {
        self.len() == 0
    }

    pub(super) fn get(&self, row: usize) -> Option<Cow<'_, str>> {
        match self {
            Self::Listed(names) => names.get(row).map(|name| Cow::Borrowed(name.as_str())),
            Self::Made { len, make, .. } => (row < *len).then(|| Cow::Owned(make(row))),
        }
    }

    pub(super) fn iter(&self) -> impl Iterator<Item = Cow<'_, str>> {
        (0..self.len()).filter_map(|row| self.get(row))
    }

    /// Returns the columns of the widest name
    pub(super) fn widest(&self) -> usize {
        match self {
            Self::Listed(names) => widest(names),
            Self::Made { widest, .. } => *widest,
        }
    }
}
