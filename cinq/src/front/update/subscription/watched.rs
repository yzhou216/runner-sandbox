// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! The files that the watch looks at, kept from one message to the next

use std::{
    hash::{Hash, Hasher},
    sync::{Arc, Mutex, PoisonError},
};

use crate::back::{Watch, Workspace};

/// Files to watch, which identify the watch by their fingerprint alone, so
/// that iced hashes one number for each message instead of every file
#[derive(Clone)]
pub(super) struct Files {
    key: u64,
    list: Arc<Vec<Watch>>,
}

impl Files {
    pub(super) fn is_empty(&self) -> bool {
        self.list.is_empty()
    }

    pub(super) fn to_vec(&self) -> Vec<Watch> {
        self.list.as_ref().clone()
    }
}

impl Hash for Files {
    fn hash<H: Hasher>(&self, state: &mut H) {
        self.key.hash(state);
    }
}

/// Files that the watch looked at last, which a message that leaves the
/// files as they were does not build again
#[derive(Default)]
pub(in crate::front) struct Watched(Mutex<Option<Files>>);

impl Watched {
    /// Returns the files of `workspace` to watch.  The list is built, with a
    /// path joined for each file, only when the fingerprint of the files
    /// differs from that of the list kept, and that is what the list is
    /// built from, so that the watch starts anew exactly when it did before.
    pub(super) fn of(&self, workspace: &Workspace) -> Files {
        let key = Watch::fingerprint(workspace, workspace.to_recheck());
        let mut held = self.0.lock().unwrap_or_else(PoisonError::into_inner);
        let files = held
            .take()
            .filter(|files| files.key == key)
            .unwrap_or_else(|| Files {
                key,
                list: Arc::new(Watch::all(workspace, workspace.to_recheck())),
            });
        *held = Some(files.clone());
        files
    }
}

impl Files {
    #[cfg(test)]
    pub(super) fn same_list(&self, other: &Self) -> bool {
        Arc::ptr_eq(&self.list, &other.list)
    }
}
