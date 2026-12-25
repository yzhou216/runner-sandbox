# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: summary.py STATES.json REPORTS OUT
#
# For each state of STATES.json: the status of the build, the LilyPond
# warnings and errors of each paper size (from the lines that wrap.sh
# writes before each LilyPond run), the pages of each PDF, the compressed
# pages (compress.py, with the natural gaps of the sources that LilyPond
# read), ink outside the paper, the ink contacts less those of objects that
# always touch (system brackets, multi-measure rests, glissando and voice
# follower lines) and, from round 19 on, less near misses, pairs of objects
# a gap of up to measure.TOL apart that share no ink, and, against its
# parent, the contacts that end and those
# that it adds (matched by the source of the nearest note head, as
# ncompare.py does), the PDF files and pages that change, and whether its
# MIDI files are byte for byte those of its parent.  Writes OUT/summary.txt,
# OUT/summary.json, and OUT/contacts/STATE.{all,added,ended}.tsv.
import sys
import os
import re
import csv
import json
import collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import compress
import ncompare

csv.field_size_limit(1 << 30)


def rows(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f, delimiter="\t"))


def bbox(s):
    return [float(v) for v in s.split(",")]


def artifact(r):
    a, b = r["clsA"], r["clsB"]
    if float(r["dist"]) > 0:
        return True  # Near miss: a gap of up to measure.TOL, no shared ink
    if {a, b} == {"brtip", "stem"}:
        return True
    if "diag" in (a, b):
        other = b if a == "diag" else a
        d = bbox(r["bboxA"] if a == "diag" else r["bboxB"])
        w, h = d[2] - d[0], d[3] - d[1]
        if other in ("stem", "staff", "ledger") and w > 8 and h < 4:
            return True  # Multi-measure rest
        if other in ("staff", "ledger") and w > 3 and h > 3:
            return True  # Glissando or voice follower line across lines
    return False


def paper(key):
    k = key.lower()
    return "letter" if re.search(r"(^|[-_.])let", k) else "a4"


def kindname(r):
    return f"{r['clsA']}x{r['clsB']}"


def warnings(log):
    out = collections.Counter()
    cur = "?"
    if not os.path.exists(log):
        return out
    for line in open(log, errors="replace"):
        m = re.match(r"### run paper=(\S+) file=(\S+)", line)
        if m:
            cur = m.group(1)
            continue
        if re.search(r"warning|error|programming|cannot fit|compressed", line, re.I) and not line.startswith("Fontconfig"):
            msg = re.sub(r"^.*?/(?:ly|src)/[^/]+/", "", line.strip())
            out[(cur, msg)] += 1
    return out


def files(rep):
    return {r["key"]: r[list(r.keys())[2]] if len(r) > 2 else "" for r in rows(os.path.join(rep, "files.tsv"))}


def file_hashes(rep):
    p = os.path.join(rep, "files.tsv")
    out = {}
    if os.path.exists(p):
        for line in open(p):
            k, n, h = line.rstrip("\n").split("\t")
            out[k] = h
    return out


def page_md5(rep):
    out = {}
    for r in rows(os.path.join(rep, "pages.tsv")):
        out[(r["key"], int(r["page"]))] = r["render_md5"]
    return out


def main():
    states = json.load(open(sys.argv[1]))
    rep, out = sys.argv[2], sys.argv[3]
    os.makedirs(os.path.join(out, "contacts"), exist_ok=True)
    S = open(os.path.join(out, "summary.txt"), "w")
    J = {}
    for st in states:
        name = st["state"]
        d = os.path.join(rep, name)
        status = open(os.path.join(d, "status.txt")).read().strip() if os.path.exists(os.path.join(d, "status.txt")) else "missing"
        info = dict(status=status)
        w = warnings(os.path.join(d, "piece.log"))
        info["warnings"] = [f"{p}: {m} (x{n})" for (p, m), n in sorted(w.items())]
        npages = collections.Counter(r["key"] for r in rows(os.path.join(d, "pages.tsv")))
        info["pages"] = dict(npages)
        outside = [f"{r['key']}:{r['page']}" for r in rows(os.path.join(d, "pages.tsv")) if r.get("outside") == "1"]
        info["outside"] = outside
        src = os.path.join(d, "ly")
        if os.path.isdir(src):
            nat, _, bad = compress.compressed(d, src)
            info["natural"] = f"staff {nat['staff']:g} system {nat['system']:g}"
            info["compressed"] = [f"{compress.paper(k)} {re.sub(r'^.*/', '', k)} p{pg}/{npages[k]}: "
                                  + ", ".join(f"{kk} {vv:.2f}" for kk, vv in sorted(v.items())) for (k, pg), v in sorted(bad.items())]
        else:
            info["compressed"] = ["no sources"]
        cs = [r for r in rows(os.path.join(d, "contacts.tsv")) if not artifact(r)]
        info["contacts"] = len(cs)
        info["kinds"] = dict(collections.Counter(kindname(r) for r in cs))
        hdr = list(cs[0].keys()) if cs else []
        if cs:
            ncompare.write_rows(os.path.join(out, "contacts", name + ".all.tsv"), cs, hdr)
        par = st.get("parent")
        pd = os.path.join(rep, par) if par else None
        if pd and os.path.isdir(pd):
            pcs = [r for r in rows(os.path.join(pd, "contacts.tsv")) if not artifact(r)]
            ended, added = ncompare.match(pcs, cs, ncompare.LineMap(rep, par, name))
            info["ended"] = dict(collections.Counter(kindname(r) for r in ended))
            info["added"] = dict(collections.Counter(kindname(r) for r in added))
            h = hdr or (list(pcs[0].keys()) if pcs else [])
            if h:
                ncompare.write_rows(os.path.join(out, "contacts", name + ".ended.tsv"), ended, h)
                ncompare.write_rows(os.path.join(out, "contacts", name + ".added.tsv"), added, h)
            fa, fb = file_hashes(pd), file_hashes(d)
            mids = sorted(k for k in set(fa) | set(fb) if k.endswith(".mid"))
            info["midi_same"] = all(fa.get(k) == fb.get(k) for k in mids) and bool(mids)
            info["midi_diff"] = [k for k in mids if fa.get(k) != fb.get(k)]
            pdfs = sorted(k for k in set(fa) | set(fb) if k.endswith(".pdf"))
            info["pdf_diff"] = [k for k in pdfs if fa.get(k) != fb.get(k)]
            pa, pb = page_md5(pd), page_md5(d)
            info["pages_diff"] = [f"{re.sub(r'^.*/', '', k)}:{p}" for (k, p) in sorted(set(pa) | set(pb)) if pa.get((k, p)) != pb.get((k, p))]
            pw = warnings(os.path.join(pd, "piece.log"))
            info["warnings_parent"] = [f"{p}: {m} (x{n})" for (p, m), n in sorted(pw.items())]
            info["pages_parent"] = dict(collections.Counter(r["key"] for r in rows(os.path.join(pd, "pages.tsv"))))
        J[name] = info
        print(f"=== {name} {st['piece']} {st.get('patch') or ''} parent={par or '-'} status={status}", file=S)
        for k in ("warnings", "outside", "compressed"):
            for x in info.get(k) or []:
                print(f"  {k}: {x}", file=S)
        if "natural" in info:
            print(f"  natural: {info['natural']}; compressed pages: {len(info['compressed'])}", file=S)
        print(f"  contacts: {info['contacts']} {info['kinds']}", file=S)
        if "ended" in info:
            print(f"  ended: {sum(info['ended'].values())} {info['ended']}; added: {sum(info['added'].values())} {info['added']}", file=S)
            print(f"  midi same as parent: {info['midi_same']} {info['midi_diff'] or ''}", file=S)
            if info["pages"] != info["pages_parent"]:
                print(f"  pages: {info['pages_parent']} -> {info['pages']}", file=S)
            print(f"  pdf files changed: {len(info['pdf_diff'])}; pages changed: {' '.join(info['pages_diff'][:40])}", file=S)
            if info["warnings_parent"] != info["warnings"]:
                print(f"  parent warnings: {info['warnings_parent']}", file=S)
        if os.path.exists(os.path.join(d, "midipub.txt")):
            for line in open(os.path.join(d, "midipub.txt")):
                if not line.startswith(("new:", "published:")):
                    print(f"  midipub: {line.rstrip()}", file=S)
        for f in ("check-pieces.txt", "check-glyphs.txt"):
            p = os.path.join(d, f)
            if os.path.exists(p):
                last = open(p).read().strip().splitlines()[-1:] or [""]
                print(f"  {f}: {last[0]}", file=S)
        print(file=S)
    S.close()
    json.dump(J, open(os.path.join(out, "summary.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
