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
    n += rewrite_seeds(data);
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
    let _ = TABLE.set(table.clone());
    let _ = SEEDS.set(
        table
            .iter()
            .map(|(k, v)| {
                let mut a = [0u8; 10];
                let mut b = [0u8; 10];
                a.copy_from_slice(&k[..10]);
                b.copy_from_slice(&v[..10]);
                (a, b)
            })
            .collect(),
    );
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
    let mut sigs: BTreeMap<(String, String), (usize, String)> = BTreeMap::new();
    let mut summary = String::from("label\tentries\tidentical\tpath-only\tbuild-id-only\tcompressed-only\tdiffers\tonly-a\tonly-b\tmeta\n");

    // Pair the build-ids of the ELF files that exist in both trees
    let mut id_map: HashMap<String, String> = HashMap::new();
    for (label, pa) in &a.labels {
        let Some(pb) = b.labels.get(label) else { continue };
        let ra = a.root.join("store").join(base_name(pa));
        let rb = b.root.join("store").join(base_name(pb));
        let (mut ea, mut eb) = (BTreeMap::new(), BTreeMap::new());
        walk(&ra, "", &mut ea);
        walk(&rb, "", &mut eb);
        for (k, x) in &ea {
            if let (Entry::File { path: p, .. }, Some(Entry::File { path: q, .. })) = (x, eb.get(k)) {
                if let (Some(i), Some(j)) = (
                    build_id(&fs::read(p).unwrap_or_default()),
                    build_id(&fs::read(q).unwrap_or_default()),
                ) {
                    id_map.insert(i, j);
                }
            }
        }
    }

    let only = std::env::var("ONLY").ok();
    for (label, pa) in &a.labels {
        if only.as_ref().is_some_and(|o| !label.contains(o.as_str())) {
            continue;
        }
        let Some(pb) = b.labels.get(label) else { continue };
        let ra = a.root.join("store").join(base_name(pa));
        let rb = b.root.join("store").join(base_name(pb));
        let mut ea = BTreeMap::new();
        let mut eb = BTreeMap::new();
        walk(&ra, "", &mut ea);
        walk(&rb, "", &mut eb);

        // Debug files are named by build-id: name those of A by the build-id
        // of the counterpart in B of the ELF file they belong to
        let rekey = |e: BTreeMap<String, Entry>, to_b: Option<&HashMap<String, String>>| {
            e.into_iter()
                .filter(|(k, v)| {
                    !(matches!(v, Entry::Dir)
                        && k.strip_prefix("lib/debug/.build-id/").is_some_and(|r| r.len() == 2))
                })
                .map(|(k, v)| {
                    let v = match (v, to_b) {
                        (Entry::Link(t), Some(m)) => Entry::Link(map_target(&t, m)),
                        (v, _) => v,
                    };
                    let id = k
                        .strip_prefix("lib/debug/.build-id/")
                        .and_then(|r| r.rsplit_once('.').map(|(s, _)| s))
                        .map(|r| r.replace('/', ""));
                    match (id, to_b) {
                        (Some(id), Some(m)) => {
                            let id = m.get(&id).cloned().unwrap_or(id);
                            let ext = k.rsplit_once('.').map_or("", |(_, e)| e);
                            (format!("lib/debug/.build-id/{}/{}.{}", &id[..2], &id[2..], ext), v)
                        }
                        _ => (k, v),
                    }
                })
                .collect::<BTreeMap<String, Entry>>()
        };
        let ea = rekey(ea, Some(&id_map));
        let eb = rekey(eb, None);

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
                    let sig = structure_sig(&ma.data, &mb.data);
                    if sig == "elf[layout-only]" {
                        comp += 1;
                        row("sections-equal", "");
                        continue;
                    }
                    if debug_only(&sig) && dwarf_equal(&ma.data, &mb.data, &out.join("tmp"), &table) == Some(true) {
                        comp += 1;
                        row("dwarf-equal", &sig);
                        continue;
                    }
                    differs += 1;
                    let first = ma.data.iter().zip(mb.data.iter()).position(|(p, q)| p != q);
                    let ndiff = ma.data.iter().zip(mb.data.iter()).filter(|(p, q)| p != q).count();
                    let e = sigs.entry((label.clone(), sig.clone())).or_insert((0, k.clone()));
                    e.0 += 1;
                    row(
                        "differs",
                        &format!(
                            "size {} {} first {} bytes {} {}",
                            ma.data.len(),
                            mb.data.len(),
                            first.map_or("-".into(), |f| f.to_string()),
                            ndiff,
                            sig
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
    let sigtxt: String = sigs
        .iter()
        .map(|((l, s), (c, ex))| format!("{l}\t{c}\t{s}\t{ex}\n"))
        .collect();
    fs::write(out.join("signatures.tsv"), format!("label\tfiles\tsignature\texample\n{sigtxt}")).unwrap();
    std::io::stdout().write_all(summary.as_bytes()).unwrap();
}

struct Section<'a> {
    name: String,
    kind: usize,
    flags: usize,
    addr: usize,
    align: usize,
    entsize: usize,
    data: std::borrow::Cow<'a, [u8]>,
}

static TABLE: std::sync::OnceLock<HashMap<[u8; 32], [u8; 32]>> = std::sync::OnceLock::new();

/// Runs a decompressor over `data`
fn pipe(cmd: &str, args: &[&str], data: &[u8]) -> Option<Vec<u8>> {
    use std::process::Stdio;
    let mut child = Command::new(cmd).args(args).stdin(Stdio::piped()).stdout(Stdio::piped()).spawn().ok()?;
    let mut stdin = child.stdin.take()?;
    let input = data.to_vec();
    let writer = std::thread::spawn(move || {
        let _ = stdin.write_all(&input);
    });
    let out = child.wait_with_output().ok()?;
    let _ = writer.join();
    out.status.success().then_some(out.stdout)
}

/// Decompresses the contents of an SHF_COMPRESSED section
fn inflate(d: &[u8]) -> Option<Vec<u8>> {
    if d.len() < 24 {
        return None;
    }
    match u32le(d, 0) {
        1 => pipe("perl", &["-MCompress::Zlib", "-0777", "-ne", "print uncompress($_)"], &d[24..]),
        2 => pipe("zstd", &["-dc"], &d[24..]),
        _ => None,
    }
}

fn sections(d: &[u8], side_a: bool) -> Option<Vec<Section<'_>>> {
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
    let mut v = Vec::new();
    for i in 0..shnum {
        let no = stroff + u32le(d, sh(i));
        let end = d.get(no..)?.iter().position(|&c| c == 0).map_or(d.len(), |p| no + p);
        let kind = u32le(d, sh(i) + 4);
        let off = u64le(d, sh(i) + 24);
        let size = u64le(d, sh(i) + 32);
        let flags = u64le(d, sh(i) + 8);
        let raw = if kind == 8 || off + size > d.len() { &d[0..0] } else { &d[off..off + size] };
        let data = if flags & 0x800 != 0 {
            let mut x = inflate(raw).unwrap_or_else(|| raw.to_vec());
            if side_a {
                if let Some(t) = TABLE.get() {
                    rewrite(&mut x, t);
                }
            }
            std::borrow::Cow::Owned(x)
        } else {
            std::borrow::Cow::Borrowed(raw)
        };
        v.push(Section {
            name: String::from_utf8_lossy(&d[no..end]).to_string(),
            kind,
            flags,
            addr: u64le(d, sh(i) + 16),
            align: u64le(d, sh(i) + 48),
            entsize: u64le(d, sh(i) + 56),
            data,
        });
    }
    Some(v)
}

/// Describes how two ELF files differ, section by section
fn elf_sig(a: &[u8], b: &[u8]) -> Option<String> {
    let (sa, sb) = (sections(a, true)?, sections(b, false)?);
    let mut parts: Vec<String> = Vec::new();
    for x in &sa {
        match sb.iter().find(|y| y.name == x.name) {
            None => parts.push(format!("{}:only-a", class_of(&x.name))),
            Some(y) => {
                let mut why = Vec::new();
                if x.kind != y.kind || x.flags != y.flags || x.addr != y.addr || x.entsize != y.entsize {
                    why.push("header");
                }
                if x.align != y.align {
                    why.push("align");
                }
                if x.data != y.data {
                    why.push(if x.data.len() != y.data.len() { "size" } else { "content" });
                }
                if !why.is_empty() {
                    parts.push(format!("{}:{}", class_of(&x.name), why.join("+")));
                }
            }
        }
    }
    for y in &sb {
        if !sa.iter().any(|x| x.name == y.name) {
            parts.push(format!("{}:only-b", class_of(&y.name)));
        }
    }
    // Program headers, ignoring offsets
    let ph = |d: &[u8]| -> Vec<(usize, usize, usize, usize, usize, usize)> {
        let off = u64le(d, 0x20);
        let sz = u16le(d, 0x36);
        let n = u16le(d, 0x38);
        (0..n)
            .filter(|i| off + (i + 1) * sz <= d.len())
            .map(|i| {
                let o = off + i * sz;
                (u32le(d, o), u32le(d, o + 4), u64le(d, o + 16), u64le(d, o + 32), u64le(d, o + 40), u64le(d, o + 48))
            })
            .collect()
    };
    if ph(a) != ph(b) {
        parts.push("program-headers".into());
    }
    parts.sort();
    parts.dedup();
    if parts.is_empty() {
        parts.push("layout-only".into());
    }
    Some(parts.join(","))
}

/// Parses a GNU ar archive into (member name, data)
fn ar_members(d: &[u8]) -> Option<Vec<(String, &[u8])>> {
    if d.len() < 8 || &d[..8] != b"!<arch>\n" {
        return None;
    }
    let mut v = Vec::new();
    let mut names: &[u8] = &[];
    let mut o = 8;
    while o + 60 <= d.len() {
        let h = &d[o..o + 60];
        let raw = String::from_utf8_lossy(&h[..16]).trim_end().to_string();
        let size: usize = String::from_utf8_lossy(&h[48..58]).trim().parse().ok()?;
        let body = d.get(o + 60..o + 60 + size)?;
        let name = if raw == "//" {
            names = body;
            o += 60 + size + (size & 1);
            continue;
        } else if raw == "/" || raw == "/SYM64/" {
            o += 60 + size + (size & 1);
            continue;
        } else if let Some(n) = raw.strip_prefix('/') {
            let off: usize = n.trim().parse().ok()?;
            let end = names[off..].iter().position(|&c| c == b'\n').map_or(names.len(), |p| off + p);
            String::from_utf8_lossy(&names[off..end]).trim_end_matches('/').to_string()
        } else {
            raw.trim_end_matches('/').to_string()
        };
        v.push((name, body));
        o += 60 + size + (size & 1);
    }
    Some(v)
}

/// Describes how two files differ at a level an explanation can use
fn structure_sig(a: &[u8], b: &[u8]) -> String {
    if let Some(s) = elf_sig(a, b) {
        return format!("elf[{s}]");
    }
    if let (Some(ma), Some(mb)) = (ar_members(a), ar_members(b)) {
        let mut sigs: BTreeMap<String, Vec<String>> = BTreeMap::new();
        let mut note = |s: String, n: &str| sigs.entry(s).or_default().push(n.to_string());
        // Members of one name pair up by occurrence
        let nth = |v: &Vec<(String, &[u8])>, i: usize| -> usize { v[..i].iter().filter(|(m, _)| *m == v[i].0).count() };
        let find = ar_find;
        for (i, (n, x)) in ma.iter().enumerate() {
            match find(&mb, n, nth(&ma, i)) {
                None => note("member-only-a".into(), n),
                Some(y) if *x != y => note(
                    match elf_sig(x, y) {
                        Some(s) => format!("elf[{s}]"),
                        None => "raw".into(),
                    },
                    n,
                ),
                _ => {}
            }
        }
        for (i, (n, _)) in mb.iter().enumerate() {
            if find(&ma, n, nth(&mb, i)).is_none() {
                note("member-only-b".into(), n);
            }
        }
        let body: Vec<String> = sigs
            .iter()
            .map(|(s, v)| {
                let names = if v.len() <= 3 { format!("@{}", v.join(",")) } else { String::new() };
                format!("{}x{s}{names}", v.len())
            })
            .collect();
        return format!("ar[{}]", body.join(";"));
    }
    if let (Ok(ta), Ok(tb)) = (std::str::from_utf8(a), std::str::from_utf8(b)) {
        let la: Vec<&str> = ta.lines().collect();
        let lb: Vec<&str> = tb.lines().collect();
        let n = la.iter().zip(lb.iter()).filter(|(p, q)| p != q).count() + la.len().abs_diff(lb.len());
        let first = la.iter().zip(lb.iter()).find(|(p, q)| p != q);
        return format!(
            "text[{n} lines differ; first: {} | {}]",
            first.map_or("-".to_string(), |(p, _)| p.chars().take(100).collect()),
            first.map_or("-".to_string(), |(_, q)| q.chars().take(100).collect())
        );
    }
    "binary".into()
}

/// Build-id of an ELF file as a hex string
fn build_id(d: &[u8]) -> Option<String> {
    let mut c = d.to_vec();
    mask_elf(&mut c)
}

/// Groups the names of sections that exist once per function or object
fn class_of(name: &str) -> String {
    for p in [".rela.", ".text.", ".rodata.", ".data.rel.ro.", ".data.", ".bss.", ".debug_", ".init_array.", ".fini_array."] {
        if name.starts_with(p) {
            return format!("{p}*");
        }
    }
    name.to_string()
}

/// Maps the build-id inside a link target such as `.build-id/ab/cdef.debug`
fn map_target(t: &str, m: &HashMap<String, String>) -> String {
    let Some(i) = t.find(".build-id/") else { return t.to_string() };
    let head = &t[..i + ".build-id/".len()];
    let rest = &t[i + ".build-id/".len()..];
    let (stem, ext) = rest.rsplit_once('.').unwrap_or((rest, ""));
    let id = stem.replace('/', "");
    match m.get(&id) {
        Some(b) => format!("{head}{}/{}.{ext}", &b[..2], &b[2..]),
        None => t.to_string(),
    }
}

/// Compares the DWARF of two ELF files by its textual dump without string
/// offsets, which differ when the linker merges strings in another order
fn dwarf_equal(a: &[u8], b: &[u8], tmp: &Path, table: &HashMap<[u8; 32], [u8; 32]>) -> Option<bool> {
    let _ = fs::create_dir_all(tmp);
    let dump = |name: &str, d: &[u8], rw: bool| -> Option<Vec<u8>> {
        let p = tmp.join(name);
        fs::write(&p, d).ok()?;
        let o = Command::new("readelf")
            .args(["--debug-dump=info,decodedline,abbrev,ranges,loc", "-W"])
            .arg(&p)
            .output()
            .ok()?;
        let _ = fs::remove_file(&p);
        let mut t = o.stdout;
        if rw {
            rewrite(&mut t, table);
        }
        // Drop "offset: 0x..." of indirect strings
        let mut out = Vec::with_capacity(t.len());
        let pat = b"offset: ";
        let mut i = 0;
        while i < t.len() {
            if t[i..].starts_with(pat) {
                i += pat.len();
                if t[i..].starts_with(b"0x") {
                    i += 2;
                }
                while i < t.len() && t[i].is_ascii_hexdigit() {
                    i += 1;
                }
            } else {
                out.push(t[i]);
                i += 1;
            }
        }
        Some(out)
    };
    let x = dump("a.dbg", a, true)?;
    let y = dump("b.dbg", b, false)?;
    (!x.is_empty()).then_some(x == y)
}

/// Whether an ELF signature names only DWARF sections
fn debug_only(sig: &str) -> bool {
    sig.strip_prefix("elf[")
        .and_then(|s| s.strip_suffix(']'))
        .is_some_and(|s| s.split(',').all(|t| t.starts_with(".debug_") || t == ".ARM.attributes:align"))
}

static SEEDS: std::sync::OnceLock<HashMap<[u8; 10], [u8; 10]>> = std::sync::OnceLock::new();

/// Rewrites `-frandom-seed=` values, which the compiler wrapper takes from
/// the first ten characters of the hash of the output path
fn rewrite_seeds(data: &mut [u8]) -> usize {
    let (Some(seeds), pat) = (SEEDS.get(), b"-frandom-seed=") else { return 0 };
    let mut n = 0;
    let mut i = 0;
    while i + pat.len() + 10 <= data.len() {
        if data[i..].starts_with(pat) {
            let s = i + pat.len();
            let mut key = [0u8; 10];
            key.copy_from_slice(&data[s..s + 10]);
            if let Some(to) = seeds.get(&key) {
                data[s..s + 10].copy_from_slice(to);
                n += 1;
            }
            i = s + 10;
        } else {
            i += 1;
        }
    }
    n
}

/// The `k`-th member of the name `n`
fn ar_find<'a>(v: &Vec<(String, &'a [u8])>, n: &str, k: usize) -> Option<&'a [u8]> {
    v.iter().filter(|(m, _)| m == n).nth(k).map(|(_, d)| *d)
}
