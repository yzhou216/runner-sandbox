# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare.py STATES.json REPORTS OUT
#
# REPORTS holds one directory per state with the files of measure.py, the
# log and the metadata of the piece, and status.txt.  For each state with
# a parent, writes to OUT/summary.txt the status, the warnings, the files,
# the pages, the MIDI notes, and the contacts that differ from the parent,
# and writes the contacts only in the parent and only in the state to
# OUT/rows/STATE.removed.tsv and OUT/rows/STATE.added.tsv.  For each state
# marked head, writes its contacts to OUT/rows/STATE.head.tsv.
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


def files(d):
    return {r[0]: (r[1], r[2]) for r in csv.reader(open(os.path.join(d, "files.tsv")), delimiter="\t")} if os.path.exists(os.path.join(d, "files.tsv")) else {}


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


def ckey(r):
    cx = (float(r["x0"]) + float(r["x1"])) / 2
    cy = (float(r["y0"]) + float(r["y1"])) / 2
    return (r["key"], r["page"], r["clsA"], r["nameA"], r["clsB"], r["nameB"]), cx, cy


def contact_diff(pa, ch):
    """Contacts of pa not matched in ch within 0.6 pt, and the reverse."""
    def index(rows):
        ix = collections.defaultdict(list)
        for r in rows:
            k, x, y = ckey(r)
            ix[k].append([x, y, r, False])
        return ix
    ia, ib = index(pa), index(ch)
    for k, la in ia.items():
        lb = ib.get(k, [])
        for ea in la:
            for eb in lb:
                if not eb[3] and abs(ea[0] - eb[0]) < 0.6 and abs(ea[1] - eb[1]) < 0.6:
                    ea[3] = eb[3] = True
                    break
    removed = [e[2] for l in ia.values() for e in l if not e[3]]
    added = [e[2] for l in ib.values() for e in l if not e[3]]
    return removed, added


def write_rows(path, rows, header):
    with open(path, "w") as f:
        print("\t".join(header), file=f)
        for r in rows:
            print("\t".join(r[h] for h in header), file=f)


def kinds(rows):
    c = collections.Counter(f"{r['clsA']}x{r['clsB']}" for r in rows)
    return ", ".join(f"{k} {v}" for k, v in sorted(c.items()))


def main():
    states = json.load(open(sys.argv[1]))
    rep, out = sys.argv[2], sys.argv[3]
    os.makedirs(os.path.join(out, "rows"), exist_ok=True)
    S = open(os.path.join(out, "summary.txt"), "w")
    header = None
    for st in states:
        d = os.path.join(rep, st["state"])
        rows = read_tsv(os.path.join(d, "contacts.tsv"))
        if rows and header is None:
            header = list(rows[0].keys())
        if st.get("head") and rows:
            write_rows(os.path.join(out, "rows", st["state"] + ".head.tsv"), rows, header)
        print(f"=== {st['state']} ({st['kind']}) {st['sha'][:9]} {st['piece']}" + (f" patch {st['patch']}" if st.get("patch") else ""), file=S)
        print(f"status: {status(d)}", file=S)
        w = warnings(d)
        print(f"warning lines: {len(w)}", file=S)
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
        fa, fb = files(pd), files(d)
        same = [k for k in fb if k in fa and fa[k][1] == fb[k][1]]
        diff = [k for k in fb if k in fa and fa[k][1] != fb[k][1]]
        print(f"files: {len(same)} same, {len(diff)} differ, only parent {sorted(set(fa) - set(fb))}, only state {sorted(set(fb) - set(fa))}", file=S)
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
        removed, added = contact_diff(read_tsv(os.path.join(pd, "contacts.tsv")), rows)
        print(f"contacts: {len(read_tsv(os.path.join(pd, 'contacts.tsv')))} -> {len(rows)}; only parent {len(removed)} ({kinds(removed)}); only state {len(added)} ({kinds(added)})", file=S)
        if header:
            write_rows(os.path.join(out, "rows", st["state"] + ".removed.tsv"), removed, header)
            write_rows(os.path.join(out, "rows", st["state"] + ".added.tsv"), added, header)
        print(file=S)
    S.close()


if __name__ == "__main__":
    main()
