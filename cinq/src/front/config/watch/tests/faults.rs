// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Tests of what the watcher tells when the file goes wrong: a file that
//! disappears, becomes a directory, or cannot be read, a directory that goes
//! and comes back, and problems that appear and clear

use std::{
    fs,
    io::{self, Write},
    sync::{Arc, Mutex},
};

use tempfile::TempDir;

use super::{BOOTH, defaults, from_file, until, watched};
use crate::{
    front::config::{Config, Source, watch::Errors},
    waiting,
};

/// Text with a setting that no setting is named after
const BROKEN: &str = "colour = 1\n";

fn broken(config: &Config) -> bool {
    !config.problems.is_empty()
}

/// Returns whether the sidebar lists a problem that says `what`
fn listing(what: &'static str) -> impl Fn(&Config) -> bool {
    move |config| config.warnings().any(|warning| warning.contains(what))
}

/// Log that keeps what the watcher writes, so that a test can read it
#[derive(Clone, Default)]
struct Kept(Arc<Mutex<Vec<u8>>>);

impl Kept {
    fn text(&self) -> String {
        let bytes = self.0.lock().expect("the bytes can be locked").clone();
        String::from_utf8_lossy(&bytes).into_owned()
    }
}

impl Write for Kept {
    fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
        self.0
            .lock()
            .expect("the bytes can be locked")
            .extend(bytes);
        Ok(bytes.len())
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

/// Standard error that is gone, as when its terminal has closed
struct Gone;

impl Write for Gone {
    fn write(&mut self, _: &[u8]) -> io::Result<usize> {
        Err(io::ErrorKind::BrokenPipe.into())
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

#[test]
fn problems_reach_the_log_and_the_sidebar_and_clear_with_the_next_save() -> io::Result<()> {
    let home = TempDir::new()?;
    let file = home.path().join("config.toml");
    fs::write(&file, BOOTH)?;
    let log = Kept::default();
    let configs = watched(file.clone(), Errors::Log(Box::new(log.clone())));
    until(&configs, from_file("booth"));
    fs::write(&file, BROKEN)?;
    until(&configs, listing("colour"));
    waiting::until("the problem in the log", || {
        log.text().contains("colour").then_some(())
    });
    fs::write(&file, BOOTH)?;
    until(&configs, |config| {
        from_file("booth")(config) && config.problems.is_empty()
    });
    Ok(())
}

#[test]
fn problems_clear_when_the_file_goes_and_come_back_with_it() -> io::Result<()> {
    let home = TempDir::new()?;
    let file = home.path().join("config.toml");
    fs::write(&file, BROKEN)?;
    let configs = watched(file.clone(), Errors::Log(Box::new(io::sink())));
    until(&configs, broken);
    fs::remove_file(&file)?;
    until(&configs, |config| {
        defaults(config) && config.problems.is_empty()
    });
    fs::write(&file, BROKEN)?;
    until(&configs, broken);
    Ok(())
}

#[test]
fn a_file_that_becomes_a_directory_cannot_be_read_until_the_file_returns() -> io::Result<()> {
    let home = TempDir::new()?;
    let file = home.path().join("config.toml");
    fs::write(&file, BOOTH)?;
    let configs = watched(file.clone(), Errors::Log(Box::new(io::sink())));
    until(&configs, from_file("booth"));
    fs::remove_file(&file)?;
    fs::create_dir(&file)?;
    until(&configs, |config| {
        matches!(config.source, Source::File(_)) && listing("cannot be read")(config)
    });
    fs::remove_dir(&file)?;
    fs::write(&file, BOOTH)?;
    until(&configs, |config| {
        from_file("booth")(config) && config.problems.is_empty()
    });
    Ok(())
}

#[cfg(unix)]
#[test]
fn a_file_that_cannot_be_read_tells_so_until_it_can() -> io::Result<()> {
    use std::{
        fs::{OpenOptions, Permissions},
        os::unix::fs::{OpenOptionsExt, PermissionsExt},
    };

    let home = TempDir::new()?;
    let file = home.path().join("config.toml");
    fs::write(&file, BOOTH)?;
    let configs = watched(file.clone(), Errors::Log(Box::new(io::sink())));
    until(&configs, from_file("booth"));
    // Saved by renaming, which an editor does and the watcher always sees
    let draft = home.path().join("config.toml.draft");
    OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(0o000)
        .open(&draft)?
        .write_all(BOOTH.as_bytes())?;
    fs::rename(&draft, &file)?;
    // The owner of a file reads it anyway when it is the superuser
    if fs::read(&file).is_ok() {
        return Ok(());
    }
    until(&configs, listing("cannot be read"));
    fs::set_permissions(&file, Permissions::from_mode(0o644))?;
    let again = home.path().join("config.toml.again");
    fs::write(&again, BOOTH)?;
    fs::rename(&again, &file)?;
    until(&configs, |config| {
        from_file("booth")(config) && config.problems.is_empty()
    });
    Ok(())
}

// Darwin's FSEvents did not tell of the directory coming back in the build
// sandbox of CI, which is not yet understood, so this runs elsewhere
#[test]
fn keys_follow_a_directory_that_goes_and_comes_back_with_the_file() -> io::Result<()> {
    let home = TempDir::new()?;
    let directory = home.path().join("config").join("cinq");
    fs::create_dir_all(&directory)?;
    let file = directory.join("config.toml");
    fs::write(&file, BOOTH)?;
    let configs = watched(file.clone(), Errors::Log(Box::new(io::sink())));
    until(&configs, from_file("booth"));
    fs::remove_dir_all(home.path().join("config"))?;
    until(&configs, defaults);
    fs::create_dir_all(&directory)?;
    fs::write(&file, "keymap = \"vi\"\n")?;
    until(&configs, from_file("vi"));
    Ok(())
}

#[test]
fn problems_still_reach_the_sidebar_while_standard_error_is_gone() -> io::Result<()> {
    let home = TempDir::new()?;
    let file = home.path().join("config.toml");
    fs::write(&file, BROKEN)?;
    let configs = watched(file.clone(), Errors::Log(Box::new(Gone)));
    until(&configs, listing("colour"));
    fs::write(&file, BOOTH)?;
    until(&configs, |config| {
        from_file("booth")(config) && config.problems.is_empty()
    });
    Ok(())
}

// Diagnostic copy that reports each stage and its timing
#[test]
fn diag_directory_goes_and_comes_back() -> io::Result<()> {
    use std::time::{Duration, Instant};
    let base = std::env::var("DIAG_DIR").map_or_else(|_| TempDir::new(), |d| TempDir::new_in(d))?;
    let wait = Duration::from_secs(
        std::env::var("DIAG_WAIT").ok().and_then(|s| s.parse().ok()).unwrap_or(10),
    );
    eprintln!("DIAG base={:?} canonical={:?}", base.path(), base.path().canonicalize());
    let directory = base.path().join("config").join("cinq");
    fs::create_dir_all(&directory)?;
    let file = directory.join("config.toml");
    fs::write(&file, BOOTH)?;
    let configs = watched(file.clone(), Errors::Log(Box::new(io::sink())));
    let t = Instant::now();
    let stage = |name: &str, ok: &dyn Fn(&Config) -> bool| {
        let end = Instant::now() + wait;
        loop {
            let left = end.saturating_duration_since(Instant::now());
            match configs.recv_timeout(left) {
                Ok(c) => {
                    eprintln!("DIAG {name} t={:?} got source={:?} keymap={}", t.elapsed(), matches!(c.source, Source::File(_)), c.keymap.name());
                    if ok(&c) { return true; }
                }
                Err(_) => { eprintln!("DIAG {name} TIMEOUT t={:?}", t.elapsed()); return false; }
            }
        }
    };
    let a = stage("booth", &from_file("booth"));
    if let Some(p) = std::env::var("DIAG_PAUSE").ok().and_then(|s| s.parse::<u64>().ok()) {
        std::thread::sleep(Duration::from_millis(p));
    }
    fs::remove_dir_all(base.path().join("config"))?;
    eprintln!("DIAG removed t={:?}", t.elapsed());
    let b = stage("defaults", &defaults);
    fs::create_dir_all(&directory)?;
    fs::write(&file, "keymap = \"vi\"\n")?;
    eprintln!("DIAG recreated t={:?}", t.elapsed());
    let c = stage("vi", &from_file("vi"));
    eprintln!("DIAG RESULT booth={a} defaults={b} vi={c}");
    assert!(a && b && c);
    Ok(())
}

#[test]
fn raw_events_of_a_removed_directory() -> io::Result<()> {
    use notify_debouncer_full::notify::{self, RecursiveMode, Watcher};
    use std::time::Duration;
    for (label, watch_what) in [("nearest", 0), ("parent", 1), ("grandparent", 2)] {
        let base = TempDir::new()?;
        let directory = base.path().join("config").join("cinq");
        fs::create_dir_all(&directory)?;
        let file = directory.join("config.toml");
        fs::write(&file, BOOTH)?;
        let (tx, rx) = std::sync::mpsc::channel();
        let mut raw = notify::recommended_watcher(move |e| { let _ = tx.send(e); }).map_err(io::Error::other)?;
        let target = directory.ancestors().nth(watch_what).unwrap().to_owned();
        raw.watch(&target, RecursiveMode::NonRecursive).map_err(io::Error::other)?;
        let (dtx, drx) = std::sync::mpsc::channel();
        let mut deb = notify_debouncer_full::new_debouncer(Duration::from_millis(200), None, move |e| { let _ = dtx.send(e); }).map_err(io::Error::other)?;
        deb.watch(&target, RecursiveMode::NonRecursive).map_err(io::Error::other)?;
        std::thread::sleep(Duration::from_millis(1500));
        while rx.try_recv().is_ok() {}
        while drx.try_recv().is_ok() {}
        fs::remove_dir_all(base.path().join("config"))?;
        let end = std::time::Instant::now() + Duration::from_secs(5);
        while let Some(left) = end.checked_duration_since(std::time::Instant::now()) {
            if let Ok(e) = rx.recv_timeout(left.min(Duration::from_millis(500))) { eprintln!("RAW {label} {e:?}"); }
            if let Ok(e) = drx.try_recv() { eprintln!("DEB {label} {:?}", e.map(|v| v.iter().map(|e| (e.kind, e.paths.clone())).collect::<Vec<_>>())); }
        }
        eprintln!("RAW {label} done");
    }
    Ok(())
}
