# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: ncompare.py STATES.json REPORTS OUT
#
# Compares the contacts of each state of STATES.json that has a parent
# with those of its parent by the source of the note head nearest to each
# contact (the headsrc column of measure.py), not by position or bar, so
# that a contact keeps its identity when the systems or pages reflow.  The
# lines of the state map to the lines of the parent by difflib on the two
# copies of each file that LilyPond read (REPORTS/STATE/ly); a contact
# matches one of the parent with the same file (PDF), classes, glyph
# names, and source file of its note head, on the same mapped line, or
# else on a line at most 2 apart.  Writes OUT/nsummary.txt and the
# unmatched contacts to OUT/nrows/STATE.ended.tsv (only in the parent) and
# OUT/nrows/STATE.added.tsv (only in the state); for each head state its
# contacts go to OUT/nrows/STATE.head.tsv.
import sys
import os
import csv
import json
import difflib
import collections

csv.field_size_limit(1 << 30)


def read_tsv(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f, delimiter="\t"))


def lines_of(rep, state, path):
    p = os.path.join(rep, state, "ly", path)
    try:
        return open(p, encoding="utf-8", errors="replace").read().split("\n")
    except OSError:
        return None


class LineMap:
    """Maps the lines of the files of a state to those of its parent."""

    def __init__(self, rep, parent, state):
        self.rep, self.parent, self.state, self.maps = rep, parent, state, {}

    def get(self, path, line):
        if path not in self.maps:
            a, b = lines_of(self.rep, self.parent, path), lines_of(self.rep, self.state, path)
            m = {}
            if a is not None and b is not None:
                sm = difflib.SequenceMatcher(None, a, b, autojunk=False)
                for tag, i1, i2, j1, j2 in sm.get_opcodes():
                    for j in range(j1, j2):
                        if tag == "equal":
                            m[j + 1] = i1 + (j - j1) + 1
                        else:
                            # A changed line maps to the changed lines of the
                            # parent in proportion
                            k = i1 + ((j - j1) * max(i2 - i1, 1)) // max(j2 - j1, 1)
                            m[j + 1] = min(k, max(i2 - 1, i1)) + 1
            self.maps[path] = m
        return self.maps[path].get(line, line)


def head_of(r):
    s = r.get("headsrc") or "-"
    if s == "-":
        return None, None
    path, line, _ = s.rsplit(":", 2)
    return path, int(line)


def kind(r):
    return f"{r['clsA']}x{r['clsB']}"


def kinds(rows):
    c = collections.Counter(kind(r) for r in rows)
    return ", ".join(f"{k} {v}" for k, v in sorted(c.items()))


def match(pa, ch, lm):
    """Contacts of pa not matched in ch, and the reverse."""
    def key(r):
        return (r["key"], r["clsA"], r["nameA"], r["clsB"], r["nameB"])
    A = collections.defaultdict(list)
    for r in pa:
        path, line = head_of(r)
        A[key(r) + (path,)].append([line, r, False])
    B = collections.defaultdict(list)
    for r in ch:
        path, line = head_of(r)
        mline = lm.get(path, line) if path is not None else None
        B[key(r) + (path,)].append([mline, r, False])
    for tol in (0, 1, 2):
        for k, lb in B.items():
            la = A.get(k, [])
            for eb in lb:
                if eb[2]:
                    continue
                for ea in la:
                    if ea[2]:
                        continue
                    if ea[0] is None or eb[0] is None:
                        ok = ea[0] is None and eb[0] is None and tol == 0
                    else:
                        ok = abs(ea[0] - eb[0]) <= tol
                    if ok:
                        ea[2] = eb[2] = True
                        break
    ended = [e[1] for l in A.values() for e in l if not e[2]]
    added = [e[1] for l in B.values() for e in l if not e[2]]
    return ended, added


def write_rows(path, rows, header):
    with open(path, "w") as f:
        print("\t".join(header), file=f)
        for r in rows:
            print("\t".join(r.get(h, "") for h in header), file=f)


def main():
    states = json.load(open(sys.argv[1]))
    rep, out = sys.argv[2], sys.argv[3]
    os.makedirs(os.path.join(out, "nrows"), exist_ok=True)
    S = open(os.path.join(out, "nsummary.txt"), "w")
    for st in states:
        d = os.path.join(rep, st["state"])
        rows = read_tsv(os.path.join(d, "contacts.tsv"))
        header = list(rows[0].keys()) if rows else []
        if st.get("head") and rows:
            write_rows(os.path.join(out, "nrows", st["state"] + ".head.tsv"), rows, header)
        par = st.get("parent")
        print(f"=== {st['state']} ({st['kind']}) {st['sha'][:9]} {st['piece']}"
              + (f" patch {st['patch']}" if st.get("patch") else ""), file=S)
        if not par:
            print(f"contacts: {len(rows)} ({kinds(rows)})", file=S)
            print(file=S)
            continue
        prow = read_tsv(os.path.join(rep, par, "contacts.tsv"))
        ended, added = match(prow, rows, LineMap(rep, par, st["state"]))
        print(f"parent {par}", file=S)
        print(f"contacts: {len(prow)} -> {len(rows)}; ended {len(ended)} ({kinds(ended)}); added {len(added)} ({kinds(added)})", file=S)
        h = header or (list(prow[0].keys()) if prow else [])
        if h:
            write_rows(os.path.join(out, "nrows", st["state"] + ".ended.tsv"), ended, h)
            write_rows(os.path.join(out, "nrows", st["state"] + ".added.tsv"), added, h)
        print(file=S)
    S.close()


if __name__ == "__main__":
    main()
