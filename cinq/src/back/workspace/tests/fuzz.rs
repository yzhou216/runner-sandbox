//! Throwaway fuzzing of show files, sandbox only

use std::path::Path;

use super::*;
use crate::fuzz;

fn seeds() -> Vec<Vec<u8>> {
    let page = include_str!(concat!(env!("CARGO_MANIFEST_DIR"), "/man/cinq-show.5.scd"));
    let demos = [
        include_str!(concat!(env!("CARGO_MANIFEST_DIR"), "/doc/demo/chains.cinq.toml")),
        include_str!(concat!(env!("CARGO_MANIFEST_DIR"), "/doc/demo/lights.cinq.toml")),
        include_str!(concat!(env!("CARGO_MANIFEST_DIR"), "/doc/demo/lists.cinq.toml")),
        include_str!(concat!(env!("CARGO_MANIFEST_DIR"), "/doc/demo/storm.cinq.toml")),
    ];
    let sample = workspace(vec![
        Cue::new(CueId(1), "1", Kind::Audio, "Storm")
            .file("storm.ogg")
            .level(-4.0)
            .build(),
        Cue::new(CueId(2), "2", Kind::Fade, "Storm out")
            .target(CueId(1))
            .build(),
    ]);
    page.split("```")
        .skip(1)
        .step_by(2)
        .map(str::to_owned)
        .chain(demos.map(str::to_owned))
        .chain([shown(&sample)])
        .map(String::into_bytes)
        .collect()
}

#[test]
#[ignore]
fn fuzz_show() {
    fuzz::run("show", seeds(), true, |bytes| {
        let text = String::from_utf8_lossy(bytes);
        if let Ok(opened) = Workspace::from_show(&text, "/show") {
            let written = opened.show(None);
            Workspace::from_show(&written, "/show")
                .unwrap_or_else(|reason| panic!("written show does not read: {reason}"));
            let elsewhere = opened.show(Some(Path::new("/elsewhere")));
            Workspace::from_show(&elsewhere, "/elsewhere")
                .unwrap_or_else(|reason| panic!("written show does not read: {reason}"));
        }
    });
}
