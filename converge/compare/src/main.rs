// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

//! Compares the store outputs of two Nixpkgs builds after normalisation.
//!
//! Usage: compare DIR_A DIR_B OUT_DIR
//!
//! Each of DIR_A and DIR_B holds `labels.tsv` (label, store path), `refs.tsv`
//! (store path, references) and `store/` with the trees of the store paths,
//! named by their base names.  The store hashes of A are mapped to those of B
//! by label and then by references, and rewritten in A to the hashes of B
//! (the length stays the same).  ELF build-id notes and debug link checksums
//! are masked, and compressed files are compared decompressed.

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::fmt::Write as _;
use std::fs;
use std::hash::{Hash, Hasher};
use std::io::Write as _;
use std::os::unix::fs::{MetadataExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::Command;

const ALPHABET: &[u8] = b"0123456789abcdfghijklmnpqrsvwxyz";

fn is_hash_char(c: u8) -> bool {
    ALPHABET.contains(&c)
}

fn base_name(path: &str) -> &str {
    path.rsplit('/').next().unwrap_or(path)
}

fn hash_part(path: &str) -> &str {
    &base_name(path)[..32]
}

fn name_part(path: &str) -> &str {
    &base_name(path)[33..]
}

struct Side {
    root: PathBuf,
    labels: BTreeMap<String, String>,
    refs: HashMap<String, Vec<String>>,
}

fn read_side(root: &str) -> Side {
    let root = PathBuf::from(root);
    let labels = fs::read_to_string(root.join("labels.tsv"))
        .expect("labels.tsv")
        .lines()
        .filter_map(|l| l.split_once('\t'))
        .map(|(a, b)| (a.to_string(), b.to_string()))
        .collect();
    let refs = fs::read_to_string(root.join("refs.tsv"))
        .expect("refs.tsv")
        .lines()
        .map(|l| {
            let (p, r) = l.split_once('\t').unwrap_or((l, ""));
            (
                p.to_string(),
                r.split_whitespace().map(str::to_string).collect(),
            )
        })
        .collect();
    Side { root, labels, refs }
}

fn signature(side: &Side, p: &str) -> Vec<String> {
    let mut v: Vec<String> = side
        .refs
        .get(p)
        .map(|r| {
            r.iter()
                .filter(|x| x.as_str() != p)
                .map(|x| name_part(x).to_string())
                .collect()
        })
        .unwrap_or_default();
    v.sort();
    v
}

/// Pairs the store paths of A with those of B
fn map_paths(a: &Side, b: &Side, log: &mut String) -> HashMap<String, String> {
    let mut map: HashMap<String, String> = HashMap::new();
    let mut rev: HashMap<String, String> = HashMap::new();
    let mut work: Vec<(String, String)> = Vec::new();
    for (label, pa) in &a.labels {
        if let Some(pb) = b.labels.get(label) {
            if name_part(pa) != name_part(pb) {
                let _ = writeln!(log, "label {label}: names differ {pa} {pb}");
            }
            work.push((pa.clone(), pb.clone()));
        }
    }
    while let Some((pa, pb)) = work.pop() {
        if map.contains_key(&pa) || rev.contains_key(&pb) {
            continue;
        }
        map.insert(pa.clone(), pb.clone());
        rev.insert(pb.clone(), pa.clone());
        let ra: Vec<&String> = a.refs.get(&pa).map(|v| v.iter().collect()).unwrap_or_default();
        let rb: Vec<&String> = b.refs.get(&pb).map(|v| v.iter().collect()).unwrap_or_default();
        let mut by_name_a: BTreeMap<&str, Vec<&String>> = BTreeMap::new();
        let mut by_name_b: BTreeMap<&str, Vec<&String>> = BTreeMap::new();
        for x in ra.iter().filter(|x| ***x != pa) {
            by_name_a.entry(name_part(x)).or_default().push(x);
        }
        for x in rb.iter().filter(|x| ***x != pb) {
            by_name_b.entry(name_part(x)).or_default().push(x);
        }
        for (name, xs) in &by_name_a {
            let Some(ys) = by_name_b.get(name) else {
                continue;
            };
            if xs.len() == 1 && ys.len() == 1 {
                work.push((xs[0].clone(), ys[0].clone()));
            } else if xs.len() == ys.len() {
                // Several paths of one name: pair by their reference names
                for x in xs {
                    let sx = signature(a, x);
                    let m: Vec<&&String> = ys.iter().filter(|y| signature(b, y) == sx).collect();
                    let n = xs.iter().filter(|z| signature(a, z) == sx).count();
                    if m.len() == 1 && n == 1 {
                        work.push(((*x).clone(), (*m[0]).clone()));
                    } else {
                        let _ = writeln!(log, "ambiguous {name} under {pa}");
                    }
                }
            }
        }
    }
    map
}

/// Rewrites the store hashes found in `data` using `table`
fn rewrite(data: &mut [u8], table: &HashMap<[u8; 32], [u8; 32]>) -> usize {
    let mut n = 0;
    if data.len() < 33 {
        return 0;
    }
    let mut j = 32;
    while j < data.len() {
        if data[j] == b'-' {
            let w = &data[j - 32..j];
            let before_ok = j == 32 || !data[j - 33].is_ascii_alphanumeric();
            if before_ok && w.iter().all(|&c| is_hash_char(c)) {
                let mut key = [0u8; 32];
                key.copy_from_slice(w);
                if let Some(to) = table.get(&key) {
                    data[j - 32..j].copy_from_slice(to);
                    n += 1;
                }
            }
        }
        j += 1;
    }
    n
}

fn u16le(d: &[u8], o: usize) -> usize {
    u16::from_le_bytes([d[o], d[o + 1]]) as usize
}
fn u32le(d: &[u8], o: usize) -> usize {
    u32::from_le_bytes([d[o], d[o + 1], d[o + 2], d[o + 3]]) as usize
}
fn u64le(d: &[u8], o: usize) -> usize {
    u64::from_le_bytes(d[o..o + 8].try_into().unwrap()) as usize
}

/// Zeroes the build-id note and the debug link checksum of a little-endian
/// ELF64 file; returns the build-id as hex if there was one
fn mask_elf(d: &mut [u8]) -> Option<String> {
    if d.len() < 64 || &d[..4] != b"\x7fELF" || d[4] != 2 || d[5] != 1 {
        return None;
    }
    let shoff = u64le(d, 0x28);
    let shentsize = u16le(d, 0x3a);
    let shnum = u16le(d, 0x3c);
    let shstrndx = u16le(d, 0x3e);
    if shoff == 0 || shnum == 0 || shoff + shnum * shentsize > d.len() || shstrndx >= shnum {
        return None;
    }
    let sh = |i: usize| shoff + i * shentsize;
    let stroff = u64le(d, sh(shstrndx) + 24);
    let mut id = None;
    for i in 0..shnum {
        let name_off = stroff + u32le(d, sh(i));
        if name_off >= d.len() {
            continue;
        }
        let end = d[name_off..].iter().position(|&c| c == 0).map_or(d.len(), |p| name_off + p);
        let name = &d[name_off..end];
        let off = u64le(d, sh(i) + 24);
        let size = u64le(d, sh(i) + 32);
        if off + size > d.len() {
            continue;
        }
        if name == b".note.gnu.build-id" && size >= 16 {
            let namesz = u32le(d, off);
            let descsz = u32le(d, off + 4);
            let desc = off + 12 + ((namesz + 3) & !3);
            if desc + descsz <= d.len() {
                id = Some(d[desc..desc + descsz].iter().map(|b| format!("{b:02x}")).collect());
                d[desc..desc + descsz].fill(0);
            }
        } else if (name == b".gnu_debuglink" || name == b".gnu_debugaltlink") && size >= 4 {
            if name == b".gnu_debuglink" {
                d[off + size - 4..off + size].fill(0);
            }
        }
    }
    id
}

fn decompress(path: &Path) -> Option<Vec<u8>> {
    let cmd = match path.extension()?.to_str()? {
        "gz" => "gzip",
        "xz" => "xz",
        "bz2" => "bzip2",
        "zst" => "zstd",
        _ => return None,
    };
    let out = Command::new(cmd).arg("-dc").arg(path).output().ok()?;
    out.status.success().then_some(out.stdout)
}

fn digest(d: &[u8]) -> u64 {
    let mut h = std::collections::hash_map::DefaultHasher::new();
    d.hash(&mut h);
    h.finish()
}

#[derive(Clone, Debug)]
enum Entry {
    Dir,
    Link(String),
    File { path: PathBuf, exec: bool },
}

fn walk(root: &Path, rel: &str, out: &mut BTreeMap<String, Entry>) {
    let dir = if rel.is_empty() { root.to_path_buf() } else { root.join(rel) };
    let Ok(rd) = fs::read_dir(&dir) else { return };
    let mut names: Vec<_> = rd.filter_map(Result::ok).map(|e| e.file_name()).collect();
    names.sort();
    for n in names {
        let n = n.to_string_lossy().to_string();
        let r = if rel.is_empty() { n.clone() } else { format!("{rel}/{n}") };
        let p = root.join(&r);
        let md = fs::symlink_metadata(&p).unwrap();
        if md.file_type().is_symlink() {
            let t = fs::read_link(&p).unwrap().to_string_lossy().to_string();
            out.insert(r, Entry::Link(t));
        } else if md.is_dir() {
            out.insert(r.clone(), Entry::Dir);
            walk(root, &r, out);
        } else {
            out.insert(r, Entry::File { path: p, exec: md.mode() & 0o111 != 0 });
        }
    }
}

fn is_elf_path(d: &[u8]) -> bool {
    d.len() > 4 && &d[..4] == b"\x7fELF"
}

struct Norm {
    data: Vec<u8>,
    // Classification of what normalisation changed
    hashes: usize,
    masked: bool,
}

fn normalise(path: &Path, table: Option<&HashMap<[u8; 32], [u8; 32]>>, do_mask: bool) -> Norm {
    let raw = fs::read(path).unwrap_or_default();
    let mut data = decompress(path).unwrap_or(raw);
    let hashes = table.map_or(0, |t| rewrite(&mut data, t));
    let mut masked = false;
    if do_mask && is_elf_path(&data) {
        masked = mask_elf(&mut data).is_some();
    }
    Norm { data, hashes, masked }
}

fn sanitize(label: &str) -> String {
    label.replace(['/', '#'], "_")
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() != 4 {
        eprintln!("usage: compare DIR_A DIR_B OUT_DIR");
        std::process::exit(2);
    }
    let a = read_side(&args[1]);
    let b = read_side(&args[2]);
    let out = PathBuf::from(&args[3]);
    fs::create_dir_all(&out).unwrap();

    let mut maplog = String::new();
    let map = map_paths(&a, &b, &mut maplog);
    let mut mapping = String::new();
    let mut table: HashMap<[u8; 32], [u8; 32]> = HashMap::new();
    for (pa, pb) in &map {
        let _ = writeln!(mapping, "{pa}\t{pb}");
        let mut ka = [0u8; 32];
        let mut kb = [0u8; 32];
        ka.copy_from_slice(hash_part(pa).as_bytes());
        kb.copy_from_slice(hash_part(pb).as_bytes());
        table.insert(ka, kb);
    }
    let unmapped_a: BTreeSet<&String> = a.refs.keys().filter(|p| !map.contains_key(*p)).collect();
    let mapped_b: HashSet<&String> = map.values().collect();
    let unmapped_b: BTreeSet<&String> = b.refs.keys().filter(|p| !mapped_b.contains(p)).collect();
    for p in &unmapped_a {
        let _ = writeln!(maplog, "unmapped A {p}");
    }
    for p in &unmapped_b {
        let _ = writeln!(maplog, "unmapped B {p}");
    }
    fs::write(out.join("mapping.tsv"), mapping).unwrap();
    fs::write(out.join("mapping.log"), maplog).unwrap();

    let mut files_tsv = String::from("label\tpath\tclass\tdetail\n");
    let mut summary = String::from("label\tentries\tidentical\tpath-only\tbuild-id-only\tcompressed-only\tdiffers\tonly-a\tonly-b\tmeta\n");

    for (label, pa) in &a.labels {
        let Some(pb) = b.labels.get(label) else { continue };
        let ra = a.root.join("store").join(base_name(pa));
        let rb = b.root.join("store").join(base_name(pb));
        let mut ea = BTreeMap::new();
        let mut eb = BTreeMap::new();
        walk(&ra, "", &mut ea);
        walk(&rb, "", &mut eb);

        // Debug files are named by build-id: key them by masked content
        let rekey = |root: &Path, e: BTreeMap<String, Entry>, t: Option<&HashMap<[u8; 32], [u8; 32]>>| {
            let mut m: BTreeMap<String, Entry> = BTreeMap::new();
            for (k, v) in e {
                if k.starts_with("lib/debug/.build-id/") && k.ends_with(".debug") {
                    if let Entry::File { path, exec } = &v {
                        let n = normalise(path, t, true);
                        m.insert(
                            format!("lib/debug/.build-id/@{:016x}.debug", digest(&n.data)),
                            Entry::File { path: path.clone(), exec: *exec },
                        );
                        continue;
                    }
                }
                m.insert(k, v);
            }
            let _ = root;
            m
        };
        let ea = rekey(&ra, ea, Some(&table));
        let eb = rekey(&rb, eb, None);

        let norm_dir = out.join("norm");
        let d = sanitize(label);
        let (mut identical, mut path_only, mut bid, mut comp, mut differs, mut only_a, mut only_b, mut meta) =
            (0, 0, 0, 0, 0, 0, 0, 0);
        let keys: BTreeSet<&String> = ea.keys().chain(eb.keys()).collect();
        for k in keys {
            let (x, y) = (ea.get(k), eb.get(k));
            let mut row = |class: &str, detail: &str| {
                let _ = writeln!(files_tsv, "{label}\t{k}\t{class}\t{detail}");
            };
            match (x, y) {
                (Some(_), None) => {
                    only_a += 1;
                    row("only-a", "");
                }
                (None, Some(_)) => {
                    only_b += 1;
                    row("only-b", "");
                }
                (Some(Entry::Dir), Some(Entry::Dir)) => identical += 1,
                (Some(Entry::Link(ta)), Some(Entry::Link(tb))) => {
                    let mut tabytes = ta.clone().into_bytes();
                    let n = rewrite(&mut tabytes, &table);
                    if tabytes == tb.as_bytes() {
                        if n > 0 { path_only += 1 } else { identical += 1 }
                    } else {
                        differs += 1;
                        row("link-differs", &format!("{ta} | {tb}"));
                    }
                }
                (Some(Entry::File { path: pa, exec: xa }), Some(Entry::File { path: pb, exec: xb })) => {
                    if xa != xb {
                        meta += 1;
                        row("mode-differs", &format!("exec {xa} {xb}"));
                    }
                    let ra = fs::read(pa).unwrap_or_default();
                    let rb = fs::read(pb).unwrap_or_default();
                    if ra == rb {
                        identical += 1;
                        continue;
                    }
                    let na = normalise(pa, Some(&table), false);
                    let nb = normalise(pb, None, false);
                    let compressed = decompress(pa).is_some();
                    if na.data == nb.data {
                        if compressed {
                            comp += 1;
                            row("compressed-only", &format!("{} hashes rewritten", na.hashes));
                        } else {
                            path_only += 1;
                            row("path-only", &format!("{} hashes rewritten", na.hashes));
                        }
                        continue;
                    }
                    let ma = normalise(pa, Some(&table), true);
                    let mb = normalise(pb, None, true);
                    if ma.data == mb.data {
                        bid += 1;
                        row("build-id-only", &format!("{} hashes rewritten", ma.hashes));
                        continue;
                    }
                    differs += 1;
                    let first = ma.data.iter().zip(mb.data.iter()).position(|(p, q)| p != q);
                    let ndiff = ma.data.iter().zip(mb.data.iter()).filter(|(p, q)| p != q).count();
                    row(
                        "differs",
                        &format!(
                            "size {} {} first {} bytes {} elf {}",
                            ma.data.len(),
                            mb.data.len(),
                            first.map_or("-".into(), |f| f.to_string()),
                            ndiff,
                            ma.masked
                        ),
                    );
                    for (side, norm) in [("a", &ma), ("b", &mb)] {
                        let p = norm_dir.join(side).join(&d).join(k);
                        fs::create_dir_all(p.parent().unwrap()).unwrap();
                        fs::write(&p, &norm.data).unwrap();
                        let _ = fs::set_permissions(&p, fs::Permissions::from_mode(0o644));
                    }
                }
                (Some(_), Some(_)) => {
                    differs += 1;
                    row("type-differs", "");
                }
                (None, None) => {}
            }
        }
        let _ = writeln!(
            summary,
            "{label}\t{}\t{identical}\t{path_only}\t{bid}\t{comp}\t{differs}\t{only_a}\t{only_b}\t{meta}",
            ea.len().max(eb.len())
        );
    }
    fs::write(out.join("files.tsv"), files_tsv).unwrap();
    fs::write(out.join("summary.tsv"), &summary).unwrap();
    std::io::stdout().write_all(summary.as_bytes()).unwrap();
}
