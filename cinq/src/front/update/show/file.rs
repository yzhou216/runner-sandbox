// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Files that hold shows and their unsaved changes: the kept file of each
//! show, and writing and removing files in place

use std::{
    fs,
    io::{self, Write},
    iter,
    path::{Component, Path, PathBuf, PrefixComponent},
};

use super::{EXTENSION, named};
use crate::{front::files::read, warn};

/// Returns the file in `unsaved_directory` that keeps the unsaved changes
/// of the show in `file`, or of a new show without one: by the path of the
/// show's file under `shows`, in which `..` takes away the directory before
/// it and a Windows drive or network share leads the path, or as
/// `untitled.cinq.toml` for a new show
pub(super) fn kept_file(unsaved_directory: &Path, file: Option<&Path>) -> PathBuf {
    match file {
        Some(file) => unsaved_directory.join("shows").join(file.components().fold(
            PathBuf::new(),
            |path, component| match component {
                Component::Prefix(prefix) => path.join(drive(prefix)),
                Component::Normal(name) => path.join(name),
                Component::ParentDir => path.parent().map_or_else(PathBuf::new, Path::to_owned),
                _ => path,
            },
        )),
        None => unsaved_directory.join(format!("untitled.{EXTENSION}")),
    }
}

/// Returns the name that a Windows drive, as `C:`, or a network share, as
/// `\\server\share`, takes at the start of a kept path: `C` or
/// `server\share`, so that the same path on two drives has two kept files.
/// The colon goes, since no file name may hold one, and so do the marks of
/// `\\?\` and `\\.\`, which only tell Windows how to read the path.
fn drive(prefix: PrefixComponent<'_>) -> String {
    prefix
        .as_os_str()
        .to_string_lossy()
        .trim_start_matches(['\\', '?', '.'])
        .replace(':', "")
}

/// Reads the kept file, or returns none when there is none.  A file that
/// cannot be read is set aside, since the next change kept would replace it
/// and with it the only copy of the changes that it holds, and the reason
/// says where it went.
pub(super) fn read_kept(file: &Path) -> Result<Option<String>, String> {
    read(file).map_err(|reason| match set_aside(file) {
        Ok(aside) => {
            warn::once(&format!(
                "set aside {} as {}",
                file.display(),
                aside.display()
            ));
            format!("{reason}, set aside as {}", named(&aside))
        }
        Err(error) => {
            warn::once(&format!("cannot set aside {}: {error}", file.display()));
            format!("{reason}, and cannot set it aside: {}", warn::words(&error))
        }
    })
}

/// Renames `file` to its own name followed by `.unreadable`, or by
/// `.unreadable.2`, `.unreadable.3`, and so on while those names are taken,
/// so that no earlier file that was set aside is lost.  Returns the new path.
fn set_aside(file: &Path) -> io::Result<PathBuf> {
    let aside = (1..1000)
        .map(|count| {
            let mut name = file.as_os_str().to_owned();
            name.push(".unreadable");
            if count > 1 {
                name.push(format!(".{count}"));
            }
            PathBuf::from(name)
        })
        .find(|aside| fs::symlink_metadata(aside).is_err())
        .ok_or_else(|| io::Error::other("too many files set aside"))?;
    fs::rename(file, &aside).map(|()| aside)
}

/// Writes `text` to a file next to `file`, which then takes its place, so
/// that a failure halfway leaves the file as it was.  The file keeps its
/// permissions, and a link to it stays a link, since the text goes to the
/// file that the link names.  A new file gets the permissions of any file
/// that the program creates.  Waiting for the disk, as saving a show does,
/// makes the text outlast a power cut as well.
pub(super) fn write(file: &Path, text: &str, wait_for_disk: bool) -> io::Result<()> {
    let file = target(file);
    let directory = file.parent().unwrap_or(Path::new("."));
    fs::create_dir_all(directory)?;
    let temporary = created_in(directory)?;
    if let Ok(metadata) = fs::metadata(&file) {
        temporary
            .as_file()
            .set_permissions(metadata.permissions())?;
    }
    temporary.as_file().write_all(text.as_bytes())?;
    if wait_for_disk {
        temporary.as_file().sync_all()?;
    }
    temporary.persist(file).map(drop).map_err(io::Error::from)
}

/// Returns the file that `file` names through its links, as far as they go
/// even where the last names a file that is not there, so that saving
/// through a dangling link creates that file rather than replacing the link.
/// A chain of links stops at the forty that a system follows at most.
fn target(file: &Path) -> PathBuf {
    fs::canonicalize(file).unwrap_or_else(|_| {
        iter::successors(Some(file.to_owned()), |link| {
            let named = fs::read_link(link).ok()?;
            Some(link.parent().unwrap_or(Path::new(".")).join(named))
        })
        .take(40)
        .last()
        .unwrap_or_else(|| file.to_owned())
    })
}

/// Returns a new, empty file in `directory` that asks for the permissions
/// any created file asks for, so that the umask narrows them as it does for
/// every other file, where tempfile on its own makes the file private
#[cfg(unix)]
fn created_in(directory: &Path) -> io::Result<tempfile::NamedTempFile> {
    use std::os::unix::fs::PermissionsExt;
    tempfile::Builder::new()
        .permissions(fs::Permissions::from_mode(0o666))
        .tempfile_in(directory)
}

#[cfg(not(unix))]
fn created_in(directory: &Path) -> io::Result<tempfile::NamedTempFile> {
    tempfile::NamedTempFile::new_in(directory)
}

pub(super) fn remove(file: &Path) -> io::Result<()> {
    match fs::remove_file(file) {
        Err(error) if error.kind() != io::ErrorKind::NotFound => Err(error),
        _ => Ok(()),
    }
}
