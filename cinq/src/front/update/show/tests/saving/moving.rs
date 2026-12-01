// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;

#[test]
#[ignore = "Save As leaves relative files going from the old directory"]
fn show_saved_in_another_directory_finds_its_relative_files_from_there() {
    let app = storm();
    let save = saving(&app, "/elsewhere/storm.cinq.toml");
    let moved = app.saved(save);
    let chosen = moved
        .workspace
        .file_name_of(Path::new("/elsewhere/sounds/rain.ogg"));
    assert_eq!(chosen, "sounds/rain.ogg");
    let typed = moved.send(Command::Edit(CueId(1), Edit::File("rain.ogg".to_owned())));
    let cue = typed.workspace.cue(CueId(1)).expect("the cue is there");
    assert_eq!(typed.workspace.file_directory(cue), Path::new("/elsewhere"));
}
