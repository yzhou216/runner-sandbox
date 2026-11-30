// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Throwaway mutation fuzzing harness for the sandbox, never part of cinq

use std::{
    alloc::{GlobalAlloc, Layout, System},
    collections::BTreeMap,
    fmt::Write as _,
    fs, panic,
    path::PathBuf,
    sync::{
        Mutex,
        atomic::{AtomicUsize, Ordering::Relaxed},
        mpsc,
    },
    thread,
    time::{Duration, Instant, SystemTime},
};

pub struct Counting;

static LIVE: AtomicUsize = AtomicUsize::new(0);
static PEAK: AtomicUsize = AtomicUsize::new(0);

fn add(bytes: usize) {
    let live = LIVE.fetch_add(bytes, Relaxed) + bytes;
    PEAK.fetch_max(live, Relaxed);
}

unsafe impl GlobalAlloc for Counting {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        let pointer = unsafe { System.alloc(layout) };
        if !pointer.is_null() {
            add(layout.size());
        }
        pointer
    }

    unsafe fn alloc_zeroed(&self, layout: Layout) -> *mut u8 {
        let pointer = unsafe { System.alloc_zeroed(layout) };
        if !pointer.is_null() {
            add(layout.size());
        }
        pointer
    }

    unsafe fn dealloc(&self, pointer: *mut u8, layout: Layout) {
        LIVE.fetch_sub(layout.size(), Relaxed);
        unsafe { System.dealloc(pointer, layout) };
    }

    unsafe fn realloc(&self, pointer: *mut u8, layout: Layout, size: usize) -> *mut u8 {
        let moved = unsafe { System.realloc(pointer, layout, size) };
        if !moved.is_null() {
            if size > layout.size() {
                add(size - layout.size());
            } else {
                LIVE.fetch_sub(layout.size() - size, Relaxed);
            }
        }
        moved
    }
}

#[global_allocator]
static ALLOCATOR: Counting = Counting;

/// Bytes that one input may add to the heap before it counts as unbounded
fn heap_limit() -> usize {
    env("FUZZ_HEAP_MB", 1024) as usize * (1 << 20)
}

pub struct Rng(u64);

impl Rng {
    pub fn new(seed: u64) -> Self {
        Self(seed | 1)
    }

    pub fn next(&mut self) -> u64 {
        self.0 ^= self.0 >> 12;
        self.0 ^= self.0 << 25;
        self.0 ^= self.0 >> 27;
        self.0.wrapping_mul(0x2545_F491_4F6C_DD1D)
    }

    pub fn below(&mut self, n: usize) -> usize {
        if n == 0 { 0 } else { (self.next() % n as u64) as usize }
    }

    pub fn chance(&mut self, one_in: usize) -> bool {
        self.below(one_in) == 0
    }
}

const EXTREMES: [u64; 24] = [
    0,
    1,
    2,
    3,
    4,
    7,
    8,
    9,
    15,
    16,
    17,
    0x7f,
    0x80,
    0xff,
    0x100,
    0x7fff,
    0x8000,
    0xffff,
    0x1_0000,
    0x00ff_ffff,
    0x7fff_ffff,
    0x8000_0000,
    0xffff_fffe,
    0xffff_ffff,
];

const BIG: [u64; 6] = [
    0x1_0000_0000,
    0x1_0000_0008,
    0x7fff_ffff_ffff_ffff,
    0x8000_0000_0000_0000,
    u64::MAX - 1,
    u64::MAX,
];

const TEXT_EXTREMES: [&str; 14] = [
    "0",
    "-1",
    "99999999999999999999999",
    "-99999999999999999999999",
    "4294967296",
    "2147483648",
    "1e308",
    "-1e308",
    "1e-320",
    "nan",
    "inf",
    "-inf",
    "0.0",
    "65536",
];

const LIMIT_BYTES: usize = 1 << 20;

fn extreme(rng: &mut Rng, length: usize) -> u64 {
    match rng.below(10) {
        0 => BIG[rng.below(BIG.len())],
        1 => length as u64,
        2 => length as u64 + 1,
        3 => (length as u64).wrapping_sub(1),
        4 => rng.next(),
        _ => EXTREMES[rng.below(EXTREMES.len())],
    }
}

fn put(data: &mut [u8], at: usize, value: u64, width: usize, big_endian: bool) {
    let bytes = if big_endian {
        value.to_be_bytes()[8 - width..].to_vec()
    } else {
        value.to_le_bytes()[..width].to_vec()
    };
    if at + width <= data.len() {
        data[at..at + width].copy_from_slice(&bytes);
    }
}

fn is_tag(window: &[u8]) -> bool {
    window
        .iter()
        .all(|byte| byte.is_ascii_alphanumeric() || *byte == b' ')
        && window.iter().any(u8::is_ascii_alphabetic)
}

fn field(rng: &mut Rng, data: &mut [u8]) {
    if data.len() < 8 {
        return;
    }
    let width = [1, 2, 4, 4, 4, 8][rng.below(6)];
    let value = extreme(rng, data.len());
    let big_endian = rng.chance(2);
    let tags: Vec<usize> = (0..data.len().saturating_sub(4))
        .filter(|&at| is_tag(&data[at..at + 4]))
        .collect();
    let at = if tags.is_empty() || rng.chance(4) {
        rng.below(data.len())
    } else {
        let tag = tags[rng.below(tags.len())];
        let delta = [-4_i64, -4, 4, 8, 8, 12, 12, 16, 20, 24, 28, 32][rng.below(12)];
        usize::try_from(tag as i64 + delta).unwrap_or(0)
    };
    put(data, at, value, width, big_endian);
}

fn digits(data: &[u8]) -> Vec<(usize, usize)> {
    let mut runs = Vec::new();
    let mut start = None;
    for (at, byte) in data.iter().enumerate() {
        match (byte.is_ascii_digit() || *byte == b'.', start) {
            (true, None) => start = Some(at),
            (false, Some(from)) => {
                runs.push((from, at));
                start = None;
            }
            _ => {}
        }
    }
    runs
}

fn lines(data: &[u8]) -> Vec<(usize, usize)> {
    let mut at = 0;
    data.split_inclusive(|&byte| byte == b'\n')
        .map(|line| {
            let range = (at, at + line.len());
            at += line.len();
            range
        })
        .collect()
}

fn step(rng: &mut Rng, data: &mut Vec<u8>, seeds: &[Vec<u8>], text: bool) {
    let length = data.len();
    match rng.below(if text { 13 } else { 10 }) {
        0 if length > 0 => {
            let at = rng.below(length);
            data[at] ^= 1 << rng.below(8);
        }
        1 if length > 0 => {
            let at = rng.below(length);
            data[at] = [0, 1, 0x7f, 0x80, 0xff, b'"', b'\n', b'['][rng.below(8)];
        }
        2 => {
            let size = match rng.below(20) {
                0 => 1 + rng.below(70_000),
                1..=5 => 1 + rng.below(1024),
                _ => 1 + rng.below(32),
            };
            let fill = match rng.below(4) {
                0 => vec![0; size],
                1 => vec![[0xff, b'[', b'{', b'"', b'\n', b'a', 0x80][rng.below(7)]; size],
                _ => (0..size).map(|_| rng.next() as u8).collect(),
            };
            let at = rng.below(length + 1);
            data.splice(at..at, fill);
        }
        3 if length > 0 => {
            let at = rng.below(length);
            let size = if rng.chance(8) {
                1 + rng.below(length - at)
            } else {
                1 + rng.below((length - at).min(64))
            };
            data.drain(at..at + size);
        }
        4 if length > 0 => {
            let from = rng.below(length);
            let size = 1 + rng.below((length - from).min(256));
            let chunk = data[from..from + size].to_vec();
            let times = if rng.chance(4) { 1 + rng.below(64) } else { 1 };
            let at = rng.below(length + 1);
            data.splice(at..at, chunk.repeat(times));
        }
        5..=7 => field(rng, data),
        8 if length > 0 => data.truncate(rng.below(length)),
        9 => {
            // Splice a piece of another seed in
            let other = &seeds[rng.below(seeds.len())];
            if !other.is_empty() {
                let from = rng.below(other.len());
                let size = 1 + rng.below((other.len() - from).min(512));
                let at = rng.below(length + 1);
                data.splice(at..at, other[from..from + size].to_vec());
            }
        }
        10 | 11 => {
            let runs = digits(&data[..]);
            if !runs.is_empty() {
                let (from, to) = runs[rng.below(runs.len())];
                let text = TEXT_EXTREMES[rng.below(TEXT_EXTREMES.len())];
                data.splice(from..to, text.bytes());
            }
        }
        12 => {
            let rows = lines(&data[..]);
            if !rows.is_empty() {
                let (from, to) = rows[rng.below(rows.len())];
                if rng.chance(2) {
                    data.drain(from..to);
                } else {
                    let line = data[from..to].to_vec();
                    let most = if rng.chance(4) { 200 } else { 3 };
                    let times = 1 + rng.below(most);
                    data.splice(from..from, line.repeat(times));
                }
            }
        }
        _ => {}
    }
}

pub fn mutate(rng: &mut Rng, seeds: &[Vec<u8>], text: bool) -> Vec<u8> {
    let mut data = seeds[rng.below(seeds.len())].clone();
    (0..1 + rng.below(6)).for_each(|_| step(rng, &mut data, seeds, text));
    data.truncate(LIMIT_BYTES);
    data
}

fn hex(data: &[u8]) -> String {
    data.iter().fold(String::new(), |mut text, byte| {
        let _ = write!(text, "{byte:02x}");
        text
    })
}

static LAST_PANIC: Mutex<String> = Mutex::new(String::new());

thread_local! {
    static SCRATCH: PathBuf = {
        static NEXT: AtomicUsize = AtomicUsize::new(0);
        let directory = std::env::temp_dir().join(format!("cinq-fuzz-{}", std::process::id()));
        let _ = fs::create_dir_all(&directory);
        directory.join(format!("input-{}", NEXT.fetch_add(1, Relaxed)))
    };
}

/// Returns a path of this thread that no other thread uses, with `extension`
pub fn scratch(extension: &str) -> PathBuf {
    SCRATCH.with(|path| path.with_extension(extension))
}

/// Writes `bytes` to the scratch file of this thread and returns its path
pub fn saved(bytes: &[u8], extension: &str) -> PathBuf {
    let path = scratch(extension);
    fs::write(&path, bytes).expect("the scratch file can be written");
    path
}

struct Worker {
    send: mpsc::Sender<Vec<u8>>,
    receive: mpsc::Receiver<Option<String>>,
}

fn worker(check: &'static (dyn Fn(&[u8]) + Send + Sync)) -> Worker {
    let (send, inputs) = mpsc::channel::<Vec<u8>>();
    let (outcomes, receive) = mpsc::channel();
    thread::Builder::new()
        .stack_size(8 << 20)
        .spawn(move || {
            while let Ok(input) = inputs.recv() {
                let outcome = panic::catch_unwind(panic::AssertUnwindSafe(|| check(&input)))
                    .err()
                    .map(|_| LAST_PANIC.lock().map(|text| text.clone()).unwrap_or_default());
                if outcomes.send(outcome).is_err() {
                    return;
                }
            }
        })
        .expect("a thread starts");
    Worker { send, receive }
}

fn env(name: &str, default: u64) -> u64 {
    std::env::var(name)
        .ok()
        .and_then(|text| text.parse().ok())
        .unwrap_or(default)
}

/// Runs `input` on `worker`, and returns the class of the failure, if any
fn attempt(
    worker: &mut Worker,
    check: &'static (dyn Fn(&[u8]) + Send + Sync),
    input: &[u8],
    limit: Duration,
) -> Option<String> {
    PEAK.store(LIVE.load(Relaxed), Relaxed);
    let base = LIVE.load(Relaxed);
    worker.send.send(input.to_vec()).ok()?;
    match worker.receive.recv_timeout(limit) {
        Ok(Some(message)) => {
            let place: String = message
                .lines()
                .take(2)
                .collect::<Vec<_>>()
                .join(" ")
                .chars()
                .map(|c| if c.is_ascii_digit() { '#' } else { c })
                .collect();
            Some(format!("panic {place}"))
        }
        Ok(None) => (PEAK.load(Relaxed).saturating_sub(base) > heap_limit())
            .then(|| "heap above the limit".to_owned()),
        Err(mpsc::RecvTimeoutError::Timeout) => {
            *worker = self::worker(check);
            Some(format!("hang over {limit:?}"))
        }
        Err(mpsc::RecvTimeoutError::Disconnected) => {
            *worker = self::worker(check);
            Some("worker died".to_owned())
        }
    }
}

fn minimized(
    worker: &mut Worker,
    check: &'static (dyn Fn(&[u8]) + Send + Sync),
    input: &[u8],
    class: &str,
) -> Vec<u8> {
    let started = Instant::now();
    let same = |worker: &mut Worker, data: &[u8]| {
        attempt(worker, check, data, Duration::from_secs(2)).as_deref() == Some(class)
    };
    let mut data = input.to_vec();
    let mut size = data.len() / 2;
    while size >= 1 && started.elapsed() < Duration::from_secs(90) {
        let mut at = 0;
        while at < data.len() && started.elapsed() < Duration::from_secs(90) {
            let end = (at + size).min(data.len());
            let candidate = [&data[..at], &data[end..]].concat();
            if same(worker, &candidate) {
                data = candidate;
            } else {
                at += size;
            }
        }
        size /= 2;
    }
    (0..data.len()).for_each(|at| {
        if data[at] != 0 && started.elapsed() < Duration::from_secs(120) {
            let mut candidate = data.clone();
            candidate[at] = 0;
            if same(worker, &candidate) {
                data = candidate;
            }
        }
    });
    data
}

pub fn run(
    name: &'static str,
    seeds: Vec<Vec<u8>>,
    text: bool,
    check: impl Fn(&[u8]) + Send + Sync + 'static,
) {
    let check: &'static (dyn Fn(&[u8]) + Send + Sync) = Box::leak(Box::new(check));
    let seconds = env("FUZZ_SECONDS", 10);
    let limit = Duration::from_millis(env("FUZZ_LIMIT_MS", 5000));
    let seed = env(
        "FUZZ_SEED",
        SystemTime::now()
            .duration_since(SystemTime::UNIX_EPOCH)
            .map_or(1, |time| time.as_nanos() as u64),
    );
    let out = PathBuf::from(std::env::var("FUZZ_OUT").unwrap_or_else(|_| "fuzz-out".to_owned()));
    let _ = fs::create_dir_all(&out);
    println!("FUZZ {name} seed={seed} seconds={seconds} seeds={}", seeds.len());
    panic::set_hook(Box::new(|info| {
        if let Ok(mut last) = LAST_PANIC.lock() {
            *last = info.to_string();
        }
    }));
    let mut rng = Rng::new(seed);
    let mut worker = worker(check);
    // Every seed is tried as it is first
    let mut tried = 0_u64;
    let mut classes: BTreeMap<String, u64> = BTreeMap::new();
    let mut hangs = 0;
    let started = Instant::now();
    let current = out.join(format!("current-{name}.bin"));
    let mut index = 0;
    while started.elapsed() < Duration::from_secs(seconds) && hangs < 3 {
        let input = if index < seeds.len() {
            seeds[index].clone()
        } else {
            mutate(&mut rng, &seeds, text)
        };
        index += 1;
        let _ = fs::write(&current, &input);
        tried += 1;
        if let Some(class) = attempt(&mut worker, check, &input, limit) {
            let count = classes.entry(class.clone()).or_insert(0);
            *count += 1;
            if *count == 1 {
                let is_hang = class.starts_with("hang");
                hangs += usize::from(is_hang);
                let small = if is_hang {
                    input.clone()
                } else {
                    minimized(&mut worker, check, &input, &class)
                };
                let number = classes.len();
                let _ = fs::write(out.join(format!("{name}-{number}.original.bin")), &input);
                let _ = fs::write(out.join(format!("{name}-{number}.min.bin")), &small);
                println!(
                    "FAIL {name} class={class:?} seed={seed} original_len={} min_len={}\nMINIMIZED_HEX {}\nMINIMIZED_LOSSY {:?}",
                    input.len(),
                    small.len(),
                    hex(&small[..small.len().min(6000)]),
                    String::from_utf8_lossy(&small[..small.len().min(3000)]),
                );
            }
        }
    }
    let _ = panic::take_hook();
    let line = format!(
        "SUMMARY {name} tried={tried} seconds={} failure_classes={} {classes:?}",
        started.elapsed().as_secs(),
        classes.len()
    );
    println!("{line}");
    let _ = fs::write(out.join(format!("{name}-summary.txt")), format!("{line}\n"));
    assert!(classes.is_empty(), "{line}");
}
