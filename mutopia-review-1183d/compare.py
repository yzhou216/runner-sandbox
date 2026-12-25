# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare.py STATES.json REPORTS OUT
#
# REPORTS holds one directory per state with the files of measure.py, the
# log and the metadata of the piece, and status.txt.  For each state,
# writes to OUT/summary.txt its status, warnings, compressed pages, and
# pages with ink outside the paper, and, for a state with a parent, what
# differs from the parent: warnings, files, pages, MIDI notes, compressed
# pages, and contacts.  Contacts are matched by file, the two classes, and
# the source of the nearest note head, then by position.  A state may give
# pmap, a list of [regex, replacement] applied to the keys of its parent,
# for files that a commit renames; parent keys that match none are left
# out.  Writes the contacts only in the parent and only in the state to
# OUT/rows/STATE.removed.tsv and OUT/rows/STATE.added.tsv, and the
# contacts of each state to OUT/rows/STATE.all.tsv.
import sys
import os
import re
import csv
import json
import collections

STAFF_MIN, SYSTEM_MIN, TOL = 5.0, 8.0, 0.02


def read_tsv(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f, delimiter="\t"))


def status(d):
    p = os.path.join(d, "status.txt")
    return open(p).read().strip() if os.path.exists(p) else "missing"


WARN = re.compile(r"warning|error|Assertion|programming|compress|Not smart|failed|unknown", re.I)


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


def mapper(pmap):
    pats = [(re.compile(a), b) for a, b in pmap]

    def f(k):
        if not pats:
            return k
        for a, b in pats:
            if a.search(k):
                return a.sub(b, k)
        return None
    return f


def files(d, m=lambda k: k):
    out = {}
    p = os.path.join(d, "files.tsv")
    if os.path.exists(p):
        for r in csv.reader(open(p), delimiter="\t"):
            k = m(r[0])
            if k is not None:
                out[k] = (r[1], r[2])
    return out


def pages(d, m=lambda k: k):
    out = collections.defaultdict(dict)
    for r in read_tsv(os.path.join(d, "pages.tsv")):
        k = m(r["key"])
        if k is not None:
            out[k][int(r["page"])] = r
    return out


def midi(d, m=lambda k: k):
    out = collections.defaultdict(list)
    for r in read_tsv(os.path.join(d, "midi.tsv")):
        k = m(r["key"])
        if k is not None:
            out[k].append(r)
    return out


def compressed(d, m=lambda k: k):
    out = collections.defaultdict(dict)
    for r in read_tsv(os.path.join(d, "gaps.tsv")):
        k = m(r["key"])
        if k is None:
            continue
        g = float(r["gap_ss"])
        lim = STAFF_MIN if r["kind"] == "staff" else SYSTEM_MIN
        if g < lim - TOL:
            p = int(r["page"])
            prev = out[k].get(p)
            out[k][p] = min(prev, g) if prev is not None else g
    return out


def contacts(d, m=lambda k: k):
    rows = []
    for r in read_tsv(os.path.join(d, "contacts.tsv")):
        k = m(r["key"])
        if k is None:
            continue
        r = dict(r)
        r["mkey"] = k
        rows.append(r)
    return rows


def short(src):
    if not src or src == "-":
        return "-"
    f, ln, col = src.rsplit(":", 2)
    return f"{f}:{ln}:{col}"


def contact_diff(pa, ch):
    """Contacts of pa not matched in ch, and the reverse."""
    def sig(r):
        return (r["mkey"], r["clsA"], r["nameA"], r["clsB"], r["nameB"])
    ua = list(pa)
    ub = list(ch)
    # By the sources of the two objects, then by the source of the
    # nearest note head
    for field in (lambda r: (r.get("srcA", "-"), r.get("srcB", "-")), lambda r: (r.get("near", "-"),)):
        ib = collections.defaultdict(list)
        for r in ub:
            ib[sig(r) + field(r)].append(r)
        rest = []
        used = set()
        for r in ua:
            k = sig(r) + field(r)
            if any(v != "-" for v in field(r)) and ib.get(k):
                used.add(id(ib[k].pop(0)))
            else:
                rest.append(r)
        ua = rest
        ub = [r for r in ub if id(r) not in used]
    rest_a, rest_b = ua, ub
    # Then by position on the same page
    removed = []
    taken = set()
    for r in rest_a:
        cx, cy = (float(r["x0"]) + float(r["x1"])) / 2, (float(r["y0"]) + float(r["y1"])) / 2
        hit = None
        for s in rest_b:
            if id(s) in taken or sig(s) != sig(r) or s["page"] != r["page"]:
                continue
            sx, sy = (float(s["x0"]) + float(s["x1"])) / 2, (float(s["y0"]) + float(s["y1"])) / 2
            if abs(sx - cx) < 0.6 and abs(sy - cy) < 0.6:
                hit = s
                break
        if hit is not None:
            taken.add(id(hit))
        else:
            removed.append(r)
    added = [s for s in rest_b if id(s) not in taken]
    return removed, added


HEADER = ["key", "page", "clsA", "nameA", "clsB", "nameB", "area", "dist", "x0", "y0", "x1", "y1",
          "srcA", "srcB", "tokA", "tokB", "near"]


def write_rows(path, rows):
    with open(path, "w") as f:
        print("\t".join(HEADER), file=f)
        for r in rows:
            print("\t".join(r.get(h, "") for h in HEADER), file=f)


def kinds(rows):
    c = collections.Counter(f"{r['clsA']}x{r['clsB']}" for r in rows)
    return ", ".join(f"{k} {v}" for k, v in sorted(c.items()))


def line(r):
    return (f"    {r['key']} p{r['page']} {r['clsA']}/{r['nameA']} x {r['clsB']}/{r['nameB']} area {float(r['area']):.3f}"
            f" at ({float(r['x0']):.1f},{float(r['y0']):.1f}) A {short(r['srcA'])} B {short(r['srcB'])} near {short(r.get('near'))}")


def fmt_comp(c):
    return "; ".join(f"{k} " + ",".join(f"{p}({g:.2f})" for p, g in sorted(v.items())) for k, v in sorted(c.items()) if v) or "none"


def main():
    states = json.load(open(sys.argv[1]))
    rep, out = sys.argv[2], sys.argv[3]
    os.makedirs(os.path.join(out, "rows"), exist_ok=True)
    S = open(os.path.join(out, "summary.txt"), "w")
    for st in states:
        d = os.path.join(rep, st["state"])
        rows = contacts(d)
        write_rows(os.path.join(out, "rows", st["state"] + ".all.tsv"), rows)
        print(f"=== {st['state']} ({st['kind']}) {st['sha'][:9]} {st['piece']}" + (f" patch {st['patch']}" if st.get("patch") else ""), file=S)
        print(f"status: {status(d)}", file=S)
        w = warnings(d)
        print(f"warning lines: {len(w)}", file=S)
        for x, n in collections.Counter(w).most_common():
            print(f"  {n} x {x[:300]}", file=S)
        pg = pages(d)
        print("pages: " + "; ".join(f"{k} {len(v)}" for k, v in sorted(pg.items())), file=S)
        outside = [(k, p) for k, v in pg.items() for p, r in v.items() if r["outside"] == "1"]
        print(f"ink outside: {sorted(outside)}", file=S)
        print(f"compressed: {fmt_comp(compressed(d))}", file=S)
        print(f"contacts: {len(rows)} ({kinds(rows)})", file=S)
        par = st.get("parent")
        if par:
            m = mapper(st.get("pmap", []))
            pd = os.path.join(rep, par)
            print(f"--- against parent {par}: status {status(pd)}", file=S)
            wa, wb = collections.Counter(warnings(pd)), collections.Counter(w)
            for k in sorted(set(wa) | set(wb)):
                if wa[k] != wb[k]:
                    print(f"  warning {wa[k]} -> {wb[k]}: {k[:300]}", file=S)
            fa, fb = files(pd, m), files(d)
            same = [k for k in fb if k in fa and fa[k][1] == fb[k][1]]
            diff = [k for k in fb if k in fa and fa[k][1] != fb[k][1]]
            print(f"  files: {len(same)} same, {len(diff)} differ, only parent {sorted(set(fa) - set(fb))}, only state {sorted(set(fb) - set(fa))}", file=S)
            for k in diff:
                print(f"    differs: {k}", file=S)
            pa, pb = pages(pd, m), pg
            npch = 0
            for k in sorted(set(pa) | set(pb)):
                na, nb = len(pa.get(k, {})), len(pb.get(k, {}))
                changed = [p for p in pb.get(k, {}) if p in pa.get(k, {}) and pa[k][p]["render_md5"] != pb[k][p]["render_md5"]]
                if na != nb or changed:
                    npch += 1
                    print(f"    pages {k}: {na} -> {nb}, changed {changed}", file=S)
            print(f"  page files changed: {npch}", file=S)
            ma, mb = midi(pd, m), midi(d)
            nmid = 0
            for k in sorted(set(ma) | set(mb)):
                A = collections.Counter((r["track"], r["channel"], r["note"], r["on"]) for r in ma.get(k, []))
                B = collections.Counter((r["track"], r["channel"], r["note"], r["on"]) for r in mb.get(k, []))
                Ad = collections.Counter((r["track"], r["channel"], r["note"], r["on"], r["off"], r["velocity"]) for r in ma.get(k, []))
                Bd = collections.Counter((r["track"], r["channel"], r["note"], r["on"], r["off"], r["velocity"]) for r in mb.get(k, []))
                if A != B or Ad != Bd:
                    nmid += 1
                    print(f"    midi {k}: notes {sum(A.values())} -> {sum(B.values())}, onset/pitch diff {sum(((A - B) + (B - A)).values())}, with off/velocity diff {sum(((Ad - Bd) + (Bd - Ad)).values())}", file=S)
            print(f"  midi files with changed notes: {nmid} of {len(set(ma) | set(mb))}", file=S)
            ca, cb = compressed(pd, m), compressed(d)
            print(f"  compressed parent: {fmt_comp(ca)}", file=S)
            removed, added = contact_diff(contacts(pd, m), rows)
            print(f"  contacts: {len(contacts(pd, m))} -> {len(rows)}; only parent {len(removed)} ({kinds(removed)}); only state {len(added)} ({kinds(added)})", file=S)
            for r in removed:
                print("   -" + line(r)[3:], file=S)
            for r in added:
                print("   +" + line(r)[3:], file=S)
            write_rows(os.path.join(out, "rows", st["state"] + ".removed.tsv"), removed)
            write_rows(os.path.join(out, "rows", st["state"] + ".added.tsv"), added)
        print(file=S)
    S.close()


if __name__ == "__main__":
    main()
