# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare.py STATES.json REPORTS OUT
#
# For each state with a "parent", compares the measurements of the state
# with those of its parent: the contacts gone and added, matched by file,
# the classes and glyph names of the two objects, and the source of each
# (its point-and-click link, or else the link of the nearest note head);
# the pages and compressed pages of each file; the warnings; the MIDI
# notes.  A contact is ink contact: a shared area or a distance of 0, as
# measured again with curves flattened to within 1e-6 pt where measure.py
# did so.  A page is compressed when two staves of a system are less than
# 4.98 staff spaces apart or two systems less than 7.98.
import sys
import os
import csv
import json
import re
import collections


def read_tsv(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f, delimiter="\t"))


def is_contact(r):
    if r["fine_area"] not in ("", "ERR"):
        return float(r["fine_area"]) > 0 or float(r["fine_dist"]) == 0
    return float(r["area"]) > 0 or float(r["dist"]) == 0


def line_of(uri):
    """FILE:LINE of FILE:LINE:COL, since a removed "!" shifts the columns
    after it on its line."""
    return ":".join(uri.split(":")[:2]) if uri.count(":") >= 2 else uri


def obj(r, s):
    uri = line_of(r["uri" + s]) or ("~" + line_of(r["near_head"]))
    return f"{r['cls' + s]}/{r['name' + s]}@{uri}"


def contacts(rep):
    c = collections.Counter()
    where = collections.defaultdict(list)
    near = []
    for r in read_tsv(os.path.join(rep, "contacts.tsv")):
        sig = (r["key"],) + tuple(sorted((obj(r, "A"), obj(r, "B"))))
        if is_contact(r):
            c[sig] += 1
            where[sig].append(f"p{r['page']} a={r['fine_area'] or r['area']} d={r['fine_dist'] or r['dist']}")
        else:
            d = float(r["fine_dist"] or r["dist"])
            if d < 0.02:
                near.append((sig, r["page"], d))
    return c, where, near


def pages(rep):
    out = collections.Counter()
    for r in read_tsv(os.path.join(rep, "pages.tsv")):
        out[r["key"]] += 1
    return out


def compressed(rep):
    out = collections.defaultdict(set)
    for r in read_tsv(os.path.join(rep, "gaps.tsv")):
        g = float(r["gap_ss"])
        if (r["kind"] == "staff" and g < 4.98) or (r["kind"] == "system" and g < 7.98):
            out[r["key"]].add(int(r["page"]))
    return out


def warnings(rep):
    p = os.path.join(rep, "piece.log")
    if not os.path.exists(p):
        return collections.Counter()
    c = collections.Counter()
    for ln in open(p, errors="replace"):
        if re.search(r"warning|error|programming", ln, re.I):
            ln = re.sub(r"/[^ :]*/", "", ln.strip())
            c[ln] += 1
    return c


def midi(rep):
    out = collections.defaultdict(list)
    for r in read_tsv(os.path.join(rep, "midi.tsv")):
        out[r["key"]].append((r["track"], r["channel"], r["note"], r["on"], r["off"], r["velocity"]))
    return out


def main():
    states, reps, out = sys.argv[1:4]
    os.makedirs(out, exist_ok=True)
    S = json.load(open(states))
    summ = open(os.path.join(out, "summary.txt"), "w")
    P = lambda *a: print(*a, file=summ)
    for s in S:
        rep = os.path.join(reps, s["state"])
        st = open(os.path.join(rep, "status.txt")).read().strip() if os.path.exists(os.path.join(rep, "status.txt")) else "missing"
        c, where, near = contacts(rep)
        cp = compressed(rep)
        pg = pages(rep)
        P(f"\n######## {s['state']} ({s['piece']} at {s['sha'][:9]}{' + ' + s['patch'] if s.get('patch') else ''}): status {st}")
        P(f"contacts {sum(c.values())}; compressed pages " + "; ".join(f"{k} {sorted(v)}" for k, v in sorted(cp.items())))
        P("pages " + "; ".join(f"{k} {v}" for k, v in sorted(pg.items())))
        with open(os.path.join(out, f"{s['state']}.contacts.txt"), "w") as f:
            for sig in sorted(c):
                print(c[sig], *sig, *where[sig], sep="\t", file=f)
        with open(os.path.join(out, f"{s['state']}.near.txt"), "w") as f:
            for sig, p, d in near:
                print(f"{d:.6g}", p, *sig, sep="\t", file=f)
        par = s.get("parent")
        if not par:
            continue
        prep = os.path.join(reps, par)
        pc, pwhere, _ = contacts(prep)
        P(f"-- against {par}")
        gone = pc - c
        added = c - pc
        P(f"contacts gone {sum(gone.values())}, added {sum(added.values())}")
        for sig in sorted(gone):
            P(f"  - {gone[sig]} {' | '.join(sig)}   [{'; '.join(pwhere[sig])}]")
        for sig in sorted(added):
            P(f"  + {added[sig]} {' | '.join(sig)}   [{'; '.join(where[sig])}]")
        ppg, pcp = pages(prep), compressed(prep)
        for k in sorted(set(pg) | set(ppg)):
            if pg.get(k) != ppg.get(k):
                P(f"  pages {k}: {ppg.get(k)} -> {pg.get(k)}")
            if cp.get(k, set()) != pcp.get(k, set()):
                P(f"  compressed {k}: {sorted(pcp.get(k, set()))} -> {sorted(cp.get(k, set()))}")
        w, pw = warnings(rep), warnings(prep)
        if w != pw:
            for ln in sorted(set(w) | set(pw)):
                if w[ln] != pw[ln]:
                    P(f"  warning {pw[ln]} -> {w[ln]}: {ln}")
        m, pm = midi(rep), midi(prep)
        for k in sorted(set(m) | set(pm)):
            a, b = pm.get(k, []), m.get(k, [])
            if a != b:
                strip = lambda rows: sorted(r[:5] for r in rows)
                P(f"  midi {k}: {'velocities only' if strip(a) == strip(b) else 'notes differ'} ({len(a)} -> {len(b)} notes)")
    summ.close()


if __name__ == "__main__":
    main()
