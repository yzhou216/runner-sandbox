// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;

fn cue_name(app: &App) -> Option<&str> {
    app.workspace.cue(CueId(1)).map(|cue| cue.name.as_str())
}

#[test]
#[ignore = "kept file equal to the saved show stays, and later undoes another program's edit"]
fn kept_file_that_a_crash_left_after_a_save_does_not_undo_a_later_edit_of_the_file() {
    let directory = temporary();
    let file = directory.path().join("storm.cinq.toml");
    let unsaved = directory.path().join("unsaved");
    write(&file, SHOW, true).expect("the show can be written");
    // The save wrote the file, and the crash came before its kept file went
    write(&kept_file(&unsaved, Some(&file)), SHOW, false).expect("the kept file can be written");
    let mut keeper = Keeper::new(Some(unsaved));
    let app = App::default().opened(Read::new(Some(file.clone()), keeper.reader().as_ref()));
    assert!(!app.show.unsaved());
    kept_by(&mut keeper, &app);
    keeper.settled();
    // Another program edits the show while cinq is closed
    write(&file, &SHOW.replace("Note", "Other"), true).expect("the show can be written");
    let again = App::default().opened(Read::new(Some(file), keeper.reader().as_ref()));
    assert_eq!(cue_name(&again), Some("Other"));
    assert!(!again.show.unsaved());
}

#[test]
#[ignore = "the failure to keep stays on the sidebar after keeping works again"]
fn failure_to_keep_goes_once_keeping_works_again() {
    let directory = temporary();
    let unsaved = directory.path().join("unsaved");
    // A file in the place of the directory fails every write, root or not
    fs::write(&unsaved, "in the way").expect("the file can be written");
    let mut keeper = Keeper::new(Some(unsaved.clone()));
    let mut app = renamed(storm(), "One");
    kept_by(&mut keeper, &app);
    keeper.settled();
    app = renamed(app, "Two");
    let failed = kept_by(&mut keeper, &app);
    assert!(failed.is_some(), "the first write failed");
    app = app.with_keep_problem(failed);
    keeper.settled();
    fs::remove_file(&unsaved).expect("the file can go");
    app = renamed(app, "Three");
    // Tells the second failure, which came before the repair
    let failed = kept_by(&mut keeper, &app);
    app = app.with_keep_problem(failed);
    keeper.settled();
    app = renamed(app, "Four");
    let failed = kept_by(&mut keeper, &app);
    app = app.with_keep_problem(failed);
    keeper.settled();
    assert!(kept_file(&unsaved, Some(Path::new(STORM))).exists());
    assert_eq!(app.problems.keep, None);
}

#[test]
#[ignore = "opening another show says the changes were kept after keeping them failed"]
fn show_that_goes_after_a_failure_to_keep_is_not_said_to_be_kept() {
    let app = renamed(storm(), "Cue").with_keep_problem(Some(
        "Cannot keep the unsaved changes to storm.cinq.toml".to_owned(),
    ));
    let opened = app.opened(found(Some(CALM), Some(SHOW), None));
    let told = opened.notices.told.unwrap_or_default();
    assert!(!told.starts_with("Kept the unsaved changes"), "{told}");
}
