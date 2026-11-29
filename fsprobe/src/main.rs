// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

// usage: fsprobe <watch> <mode> <rm> <kind> <wait_ms> <age_s>
//   watch: letters of a, b, c (directories a, a/b, a/b/c) to watch
//   mode:  one (one watcher for all paths) or each (one watcher per path)
//   rm:    b or c, the directory removed with rm -r
//   kind:  raw, deb, nocache, or both (raw next to deb)
//   wait_ms: pause between starting the watches and the removal
//   age_s: pause between making the directories and starting the watches

use std::{
    fs,
    path::{Path, PathBuf},
    process::Command,
    sync::{
        atomic::{AtomicU64, Ordering},
        Arc, Mutex,
    },
    thread,
    time::{Duration, Instant},
};

use notify_debouncer_full::{
    new_debouncer, new_debouncer_opt,
    notify::{self, Config, Event, RecommendedWatcher, RecursiveMode, Watcher},
    DebounceEventResult, NoCache,
};

struct Log {
    start: Instant,
    rm_at: AtomicU64,
    target: PathBuf,
    // label -> (events after the removal, saw an event on the removed directory itself)
    counts: Mutex<Vec<(String, usize, bool)>>,
}

impl Log {
    fn record(&self, label: &str, text: String, paths: &[PathBuf], remove: bool) {
        let ms = self.start.elapsed().as_millis() as u64;
        let rm = self.rm_at.load(Ordering::SeqCst);
        let after = ms >= rm;
        let hit = after && remove && paths.iter().any(|p| p == &self.target);
        println!(
            "{label} t={ms}ms rm+{}ms {} {text}",
            ms as i64 - rm.min(i64::MAX as u64) as i64,
            if after { "AFTER" } else { "before" }
        );
        if after {
            let mut counts = self.counts.lock().unwrap();
            if let Some(entry) = counts.iter_mut().find(|e| e.0 == label) {
                entry.1 += 1;
                entry.2 |= hit;
            } else {
                counts.push((label.to_owned(), 1, hit));
            }
        }
    }
}

fn raw_handler(log: Arc<Log>, label: String) -> impl FnMut(notify::Result<Event>) + Send + 'static {
    move |result| match result {
        Ok(event) => {
            let remove = event.kind.is_remove();
            log.record(&label, format!("{:?} {:?}", event.kind, event.paths), &event.paths, remove)
        }
        Err(error) => log.record(&label, format!("ERROR {error}"), &[], false),
    }
}

fn deb_handler(
    log: Arc<Log>,
    label: String,
) -> impl FnMut(DebounceEventResult) + Send + 'static {
    move |result| match result {
        Ok(events) => events.iter().for_each(|event| {
            let remove = event.kind.is_remove();
            log.record(&label, format!("{:?} {:?}", event.kind, event.paths), &event.paths, remove)
        }),
        Err(errors) => errors
            .iter()
            .for_each(|error| log.record(&label, format!("ERROR {error}"), &[], false)),
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let [watch, mode, rm, kind, wait_ms, age_s] = &args[..] else {
        panic!("usage: fsprobe <watch> <mode> <rm> <kind> <wait_ms> <age_s>");
    };
    let wait = Duration::from_millis(wait_ms.parse().unwrap());
    let age = Duration::from_secs(age_s.parse().unwrap());

    let base = std::env::temp_dir().join(format!("fsprobe-{}", std::process::id()));
    let c = base.join("a/b/c");
    fs::create_dir_all(&c).unwrap();
    fs::write(c.join("file"), "x").unwrap();
    let base = base.canonicalize().unwrap();
    let dir = |name: char| match name {
        'a' => base.join("a"),
        'b' => base.join("a/b"),
        _ => base.join("a/b/c"),
    };
    let target = dir(rm.chars().next().unwrap());
    let paths: Vec<PathBuf> = watch.chars().map(dir).collect();

    let log = Arc::new(Log {
        start: Instant::now(),
        rm_at: AtomicU64::new(u64::MAX),
        target: target.clone(),
        counts: Mutex::new(Vec::new()),
    });
    thread::sleep(age);

    // Each group holds the paths one watcher covers
    let groups: Vec<Vec<PathBuf>> = if mode == "one" {
        vec![paths.clone()]
    } else {
        paths.iter().map(|p| vec![p.clone()]).collect()
    };
    let mut keep: Vec<Box<dyn std::any::Any>> = Vec::new();
    let want = |k: &str| kind == k || (kind == "both" && (k == "raw" || k == "deb"));
    for group in &groups {
        if want("raw") {
            let mut w = RecommendedWatcher::new(
                raw_handler(log.clone(), "raw".into()),
                Config::default(),
            )
            .unwrap();
            group
                .iter()
                .for_each(|p| w.watch(p, RecursiveMode::NonRecursive).unwrap());
            keep.push(Box::new(w));
        }
        if want("deb") {
            let mut w = new_debouncer(
                Duration::from_millis(200),
                None,
                deb_handler(log.clone(), "deb".into()),
            )
            .unwrap();
            group
                .iter()
                .for_each(|p| w.watch(p, RecursiveMode::NonRecursive).unwrap());
            keep.push(Box::new(w));
        }
        if want("nocache") {
            let mut w = new_debouncer_opt::<_, RecommendedWatcher, NoCache>(
                Duration::from_millis(200),
                None,
                deb_handler(log.clone(), "nocache".into()),
                NoCache::new(),
                Config::default(),
            )
            .unwrap();
            group
                .iter()
                .for_each(|p| w.watch(p, RecursiveMode::NonRecursive).unwrap());
            keep.push(Box::new(w));
        }
    }

    thread::sleep(wait);
    log.rm_at
        .store(log.start.elapsed().as_millis() as u64, Ordering::SeqCst);
    let status = Command::new("rm").arg("-r").arg(&target).status().unwrap();
    assert!(status.success());
    thread::sleep(Duration::from_secs(5));

    let counts = log.counts.lock().unwrap().clone();
    let labels: &[&str] = &["raw", "deb", "nocache"];
    let summary = labels
        .iter()
        .filter(|l| want(l))
        .map(|l| {
            let (n, hit) = counts
                .iter()
                .find(|e| e.0 == *l)
                .map(|e| (e.1, e.2))
                .unwrap_or((0, false));
            format!("{l}_events={n} {l}_removed_dir={hit}")
        })
        .collect::<Vec<_>>()
        .join(" ");
    println!(
        "RESULT watch={watch} mode={mode} rm={rm} kind={kind} wait={wait_ms} age={age_s} {summary}"
    );
    drop(keep);
    let _: &Path = &base;
}
