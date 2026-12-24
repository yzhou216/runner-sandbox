# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare.py STATES.json REPORTS OUT
#
# For each state with a parent, writes to OUT/summary.txt the status, the
# warnings, the pages, the MIDI notes, and the contacts that differ from
# the parent.  Contacts are those of classified.tsv (links.py) with a
# distance of 0 or a shared area, matched between states by the PDF, the
# kinds of the two objects, and the source location of the nearest note
# head.  Writes the unmatched contacts to OUT/rows/STATE.removed.tsv and
# OUT/rows/STATE.added.tsv, and every contact of each state to
# OUT/rows/STATE.all.tsv.
import sys
import os
import re
import csv
import json
import collections


def read_tsv(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f, delimiter="\t"))


def status(d):
    p = os.path.join(d, "status.txt")
    return open(p).read().strip() if os.path.exists(p) else "missing"


WARN = re.compile(r"warning|error|Assertion|programming|compress|Not smart|failed", re.I)


def warnings(d):
    p = os.path.join(d, "piece.log")
    if not os.path.exists(p):
        return []
    out = []
    for line in open(p, errors="replace"):
        if WARN.search(line):
            line = re.sub(r"^.*?/ftp/", "", line.strip())
            line = re.sub(r"^/\S*/", "", line)
            out.append(line)
    return out


def strip_loc(w):
    return re.sub(r":\d+:\d+:", ":L:C:", w)


def pages(d):
    out = collections.defaultdict(dict)
    for r in read_tsv(os.path.join(d, "pages.tsv")):
        out[r["key"]][int(r["page"])] = r
    return out


def midi(d):
    out = collections.defaultdict(list)
    for r in read_tsv(os.path.join(d, "midi.tsv")):
        out[r["key"]].append(r)
    return out


def files(d):
    p = os.path.join(d, "files.tsv")
    return {r[0]: (r[1], r[2]) for r in csv.reader(open(p), delimiter="\t")} if os.path.exists(p) else {}


def contacts(d):
    rows = read_tsv(os.path.join(d, "classified.tsv"))
    return [r for r in rows if float(r["area"]) > 0 or float(r["dist"]) <= 1e-6]


def ckey(r):
    near = re.sub(r":\d+$", "", r["near"]) if r["near"] else ""
    ks = tuple(sorted([r["kindA"] + "/" + r["nameA"], r["kindB"] + "/" + r["nameB"]]))
    return (r["key"], ks, near or "bar" + r["bar"])


def cdiff(pa, pb):
    A = collections.defaultdict(list)
    for r in pa:
        A[ckey(r)].append(r)
    B = collections.defaultdict(list)
    for r in pb:
        B[ckey(r)].append(r)
    rem, add = [], []
    for k in set(A) | set(B):
        a, b = A.get(k, []), B.get(k, [])
        if len(a) > len(b):
            rem += a[len(b):]
        elif len(b) > len(a):
            add += b[len(a):]
    return rem, add


COLS = ["key", "page", "kindA", "nameA", "kindB", "nameB", "area", "dist", "x0", "y0", "x1", "y1", "bar", "near"]


def write_rows(path, rows):
    with open(path, "w") as f:
        print("\t".join(COLS), file=f)
        for r in sorted(rows, key=lambda r: (r["key"], int(r["page"]), float(r["y0"]))):
            print("\t".join(r.get(h, "") for h in COLS), file=f)


def kinds(rows):
    c = collections.Counter(f"{r['kindA']}x{r['kindB']}" for r in rows)
    return ", ".join(f"{k} {v}" for k, v in sorted(c.items()))


def outside(d):
    return [f"{r['key']} p{r['page']} ink {r['ink_x0']},{r['ink_y0']},{r['ink_x1']},{r['ink_y1']} of {r['width']}x{r['height']}"
            for r in read_tsv(os.path.join(d, "pages.tsv")) if r["outside"] == "1"]


def main():
    states = json.load(open(sys.argv[1]))
    rep, out = sys.argv[2], sys.argv[3]
    os.makedirs(os.path.join(out, "rows"), exist_ok=True)
    S = open(os.path.join(out, "summary.txt"), "w")
    for st in states:
        d = os.path.join(rep, st["state"])
        rows = contacts(d)
        write_rows(os.path.join(out, "rows", st["state"] + ".all.tsv"), rows)
        print(f"=== {st['state']} ({st['kind']}) {st['sha'][:9]} {st['piece']} patch {st.get('patch')} prep {st.get('prep')}", file=S)
        print(f"status: {status(d)}", file=S)
        w = warnings(d)
        print(f"warning lines: {len(w)}", file=S)
        for line in collections.Counter(strip_loc(x) for x in w).most_common():
            print(f"  {line[1]} x {line[0]}", file=S)
        pg = pages(d)
        print("pages: " + ", ".join(f"{k} {len(v)}" for k, v in sorted(pg.items())), file=S)
        for o in outside(d):
            print(f"  outside: {o}", file=S)
        print(f"contacts: {len(rows)} ({kinds(rows)})", file=S)
        par = st.get("parent")
        if par:
            pd = os.path.join(rep, par)
            print(f"parent {par}: status {status(pd)}", file=S)
            fa, fb = files(pd), files(d)
            print(f"files: same {sorted(k for k in fb if k in fa and fa[k][1] == fb[k][1])}", file=S)
            print(f"files: differ {sorted(k for k in fb if k in fa and fa[k][1] != fb[k][1])}", file=S)
            pa, pb = pages(pd), pg
            for k in sorted(set(pa) | set(pb)):
                na, nb = len(pa.get(k, {})), len(pb.get(k, {}))
                changed = [p for p in pb.get(k, {}) if p in pa.get(k, {}) and pa[k][p]["render_md5"] != pb[k][p]["render_md5"]]
                print(f"  pages {k}: {na} -> {nb}, changed {changed}", file=S)
            ma, mb = midi(pd), midi(d)
            for k in sorted(set(ma) | set(mb)):
                A = collections.Counter((r["track"], r["channel"], r["note"], r["on"]) for r in ma.get(k, []))
                B = collections.Counter((r["track"], r["channel"], r["note"], r["on"]) for r in mb.get(k, []))
                Ad = collections.Counter((r["track"], r["channel"], r["note"], r["on"], r["off"], r["velocity"]) for r in ma.get(k, []))
                Bd = collections.Counter((r["track"], r["channel"], r["note"], r["on"], r["off"], r["velocity"]) for r in mb.get(k, []))
                print(f"  midi {k}: notes {sum(A.values())} -> {sum(B.values())}, onset/pitch diff {sum(((A - B) + (B - A)).values())}, full diff {sum(((Ad - Bd) + (Bd - Ad)).values())}", file=S)
            rem, add = cdiff(contacts(pd), rows)
            print(f"contacts only parent {len(rem)} ({kinds(rem)}); only state {len(add)} ({kinds(add)})", file=S)
            for tag, rr in (("-", rem), ("+", add)):
                for r in sorted(rr, key=lambda r: (r["key"], int(r["page"]))):
                    print(f"  {tag} {r['key']} p{r['page']} {r['kindA']}/{r['nameA']} x {r['kindB']}/{r['nameB']} area {r['area']} bar {r['bar']} near {r['near']} at {r['x0']},{r['y0']}", file=S)
            write_rows(os.path.join(out, "rows", st["state"] + ".removed.tsv"), rem)
            write_rows(os.path.join(out, "rows", st["state"] + ".added.tsv"), add)
        print(file=S)
    S.close()


if __name__ == "__main__":
    main()
