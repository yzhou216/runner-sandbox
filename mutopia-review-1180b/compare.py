# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare.py STATES.json REPORTS OUT
#
# REPORTS holds one directory per state with the files of measure.py (on
# the build with point-and-click), files-nopnc.tsv (the build without it),
# the log and the metadata of the piece, status.txt, and the converted
# sources.  For each state with a parent, writes to OUT/summary.txt the
# status, the warnings, the files of the build without point-and-click,
# the pages, the MIDI notes, and the contacts that differ from the parent.
# A contact is a pair with ink in common or at distance 0.  Contacts are
# matched by PDF, classes, glyph names, and the source location of the
# nearest note head, with the lines of the state mapped to those of the
# parent (difflib on the converted sources), allowing up to 2 lines; the
# unmatched ones go to OUT/rows/STATE.removed.tsv and STATE.added.tsv.
# Head states also get OUT/rows/STATE.head.tsv.
import collections
import csv
import difflib
import json
import os
import re
import sys


def read_tsv(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f, delimiter="\t"))


def status(d):
    p = os.path.join(d, "status.txt")
    return open(p).read().strip() if os.path.exists(p) else "missing"


WARN = re.compile(r"warning|error|Assertion|programming|compress|Not smart|failed|unknown|cannot", re.I)


def warnings(d):
    p = os.path.join(d, "piece.log")
    if not os.path.exists(p):
        return []
    out = []
    for line in open(p, errors="replace"):
        if WARN.search(line):
            line = re.sub(r"^.*?/ly/[^/]+/", "", line.strip())
            line = re.sub(r"^/\S*/", "", line)
            out.append(line)
    return out


def strip_loc(w):
    return re.sub(r":\d+:\d+:", ":L:C:", w)


def files(d, name):
    p = os.path.join(d, name)
    if not os.path.exists(p):
        return {}
    return {r[0]: (r[1], r[2]) for r in csv.reader(open(p), delimiter="\t") if len(r) >= 3 and r[0] != "key"}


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


def real(r):
    return float(r["area"]) > 0 or float(r["dist"]) == 0


def sources(d):
    root = os.path.join(d, "converted")
    out = {}
    for dp, _, fn in os.walk(root):
        for f in fn:
            p = os.path.join(dp, f)
            r = os.path.relpath(p, root)
            r = r.split("/", 1)[1] if "/" in r else r
            try:
                out[r] = open(p, errors="replace").read().splitlines()
            except OSError:
                pass
    return out


def linemap(a, b):
    """Map 1-based lines of b to those of a."""
    sm = difflib.SequenceMatcher(None, a, b, autojunk=False)
    m = {}
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag == "equal" or (tag == "replace" and i2 - i1 == j2 - j1):
            for k in range(j2 - j1):
                m[j1 + k + 1] = i1 + k + 1
    return m


def loc(r):
    nh = r.get("nh") or ""
    m = re.match(r"^(.*):(\d+):(\d+)$", nh)
    return (m.group(1), int(m.group(2)), int(m.group(3))) if m else ("", 0, 0)


def source_diff(pa, ch, maps):
    """Contacts of pa not matched in ch, and the reverse."""
    def keyed(rows, mapped):
        out = []
        for r in rows:
            f, ln, col = loc(r)
            if mapped:
                mp = maps.get(f)
                ln = mp.get(ln, -ln) if mp is not None else ln
            out.append(((r["key"], r["clsA"], r["nameA"], r["clsB"], r["nameB"], f), ln, col, r))
        return out
    A, B = keyed(pa, False), keyed(ch, True)
    used_a, used_b = set(), set()
    for tol in (None, 0, 1, 2):
        for i, (ka, la, ca, ra) in enumerate(A):
            if i in used_a:
                continue
            for j, (kb, lb, cb, rb) in enumerate(B):
                if j in used_b or ka != kb:
                    continue
                ok = (la == lb and ca == cb) if tol is None else abs(la - lb) <= tol
                if ok:
                    used_a.add(i)
                    used_b.add(j)
                    break
    removed = [A[i][3] for i in range(len(A)) if i not in used_a]
    added = [B[j][3] for j in range(len(B)) if j not in used_b]
    return removed, added


def write_rows(path, rows, header):
    with open(path, "w") as f:
        print("\t".join(header), file=f)
        for r in rows:
            print("\t".join(r.get(h, "") for h in header), file=f)


def kinds(rows):
    c = collections.Counter(f"{r['clsA']}x{r['clsB']}" for r in rows)
    return ", ".join(f"{k} {v}" for k, v in sorted(c.items()))


def describe(r):
    return (f"    {r['key']} p{r['page']} {r['clsA']}:{r['nameA']} x {r['clsB']}:{r['nameB']} "
            f"area {float(r['area']):.3f} dist {float(r['dist']):.3f} at ({r['x0']},{r['y0']}) nh {r.get('nh', '')}")


def main():
    states = json.load(open(sys.argv[1]))
    rep, out = sys.argv[2], sys.argv[3]
    os.makedirs(os.path.join(out, "rows"), exist_ok=True)
    S = open(os.path.join(out, "summary.txt"), "w")
    header = None
    for st in states:
        d = os.path.join(rep, st["state"])
        allrows = read_tsv(os.path.join(d, "contacts.tsv"))
        rows = [r for r in allrows if real(r)]
        if allrows and header is None:
            header = list(allrows[0].keys())
        if st.get("head") and rows:
            write_rows(os.path.join(out, "rows", st["state"] + ".head.tsv"), rows, header)
        print(f"=== {st['state']} ({st['kind']}) {st['sha'][:9]} {st['piece']}" + (f" patch {st['patch']}" if st.get("patch") else ""), file=S)
        print(f"status: {status(d)}", file=S)
        w = warnings(d)
        print(f"warning lines: {len(w)}", file=S)
        pg = pages(d)
        for k in sorted(pg):
            print(f"  pages {k}: {len(pg[k])}", file=S)
        par = st.get("parent")
        if not par:
            for line in collections.Counter(strip_loc(x) for x in w).most_common():
                print(f"  {line[1]} x {line[0]}", file=S)
            print(f"contacts: {len(rows)} ({kinds(rows)})", file=S)
            print(file=S)
            continue
        pd = os.path.join(rep, par)
        print(f"parent {par}: status {status(pd)}", file=S)
        wa, wb = collections.Counter(strip_loc(x) for x in warnings(pd)), collections.Counter(strip_loc(x) for x in w)
        for k in sorted(set(wa) | set(wb)):
            if wa[k] != wb[k]:
                print(f"  warning {wa[k]} -> {wb[k]}: {k}", file=S)
        for name in ("files-nopnc.tsv", "files.tsv"):
            fa, fb = files(pd, name), files(d, name)
            same = [k for k in fb if k in fa and fa[k][1] == fb[k][1]]
            diff = [k for k in fb if k in fa and fa[k][1] != fb[k][1]]
            print(f"{name}: {len(same)} same, {len(diff)} differ, only parent {sorted(set(fa) - set(fb))}, only state {sorted(set(fb) - set(fa))}", file=S)
            if name == "files-nopnc.tsv":
                for k in diff:
                    print(f"  differs: {k}", file=S)
        pa, pb = pages(pd), pages(d)
        for k in sorted(set(pa) | set(pb)):
            na, nb = len(pa.get(k, {})), len(pb.get(k, {}))
            changed = [p for p in pb.get(k, {}) if p in pa.get(k, {}) and pa[k][p]["render_md5"] != pb[k][p]["render_md5"]]
            if na != nb or changed:
                print(f"  pages {k}: {na} -> {nb}, changed {changed}", file=S)
        ma, mb = midi(pd), midi(d)
        for k in sorted(set(ma) | set(mb)):
            A = collections.Counter((r["track"], r["channel"], r["note"], r["on"]) for r in ma.get(k, []))
            B = collections.Counter((r["track"], r["channel"], r["note"], r["on"]) for r in mb.get(k, []))
            Ad = collections.Counter((r["track"], r["channel"], r["note"], r["on"], r["off"], r["velocity"]) for r in ma.get(k, []))
            Bd = collections.Counter((r["track"], r["channel"], r["note"], r["on"], r["off"], r["velocity"]) for r in mb.get(k, []))
            if A != B or Ad != Bd:
                print(f"  midi {k}: notes {sum(A.values())} -> {sum(B.values())}, onset/pitch diff {sum(((A - B) + (B - A)).values())}, full diff {sum(((Ad - Bd) + (Bd - Ad)).values())}", file=S)
        prow = [r for r in read_tsv(os.path.join(pd, "contacts.tsv")) if real(r)]
        sa, sb = sources(pd), sources(d)
        maps = {f: linemap(sa[f], sb[f]) for f in sb if f in sa}
        removed, added = source_diff(prow, rows, maps)
        print(f"contacts: {len(prow)} -> {len(rows)}; only parent {len(removed)} ({kinds(removed)}); only state {len(added)} ({kinds(added)})", file=S)
        for r in removed:
            print("  - " + describe(r).strip(), file=S)
        for r in added:
            print("  + " + describe(r).strip(), file=S)
        if header:
            write_rows(os.path.join(out, "rows", st["state"] + ".removed.tsv"), removed, header)
            write_rows(os.path.join(out, "rows", st["state"] + ".added.tsv"), added, header)
        print(file=S)
    S.close()


if __name__ == "__main__":
    main()
