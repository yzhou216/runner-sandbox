# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: compare.py STATES.json REPORTS OUT
#
# For each state, writes to OUT/summary.txt its status, warnings, pages,
# compressed pages (a gap between facing outer staff lines under 5 staff
# spaces within a system or under 8 between systems, in the staff space
# of the upper staff, less 0.02 of tolerance), systems past the end of
# their staff lines by more than 0.01 pt, ink outside the page, and
# contacts by kind; and for a state with a parent, what differs: files,
# pages, MIDI notes and meta events, warnings, and the contacts matched
# by PDF, kinds, and the file and line of the nearest note head.  The
# contacts only in the parent and only in the state go to
# OUT/rows/STATE.removed.tsv and OUT/rows/STATE.added.tsv.
import sys
import os
import re
import csv
import json
import collections

csv.field_size_limit(10 ** 9)


def read_tsv(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f, delimiter="\t"))


def status(d):
    p = os.path.join(d, "status.txt")
    return open(p).read().strip() if os.path.exists(p) else "missing"


WARN = re.compile(r"warning|error|Assertion|programming|Not smart|failed|fatal", re.I)


def warnings(d):
    p = os.path.join(d, "piece.log")
    if not os.path.exists(p):
        return []
    out = []
    for line in open(p, errors="replace"):
        if WARN.search(line):
            line = line.strip()
            line = re.sub(r"\S*-lys/", "", line)
            line = re.sub(r"/\S*/ftp/", "", line)
            out.append(line)
    return out


def norm(key, rename):
    """PDF or MIDI name without zip, paper suffix, with renames applied."""
    k = key.split("/")[-1]
    paper = "A4" if ("-a4" in key) else "L" if ("-let" in key) else ""
    m = re.match(r"(.*?)(-a4|-let)?(\.pdf|\.mid)$", k)
    base = m.group(1) if m else k
    for a, b in rename.items():
        if base == a or base.startswith(a + "-"):
            base = b + base[len(a):]
    return f"{paper}:{base}" if paper else base


def pages(d, rename):
    out = collections.defaultdict(dict)
    for r in read_tsv(os.path.join(d, "pages.tsv")):
        out[norm(r["key"], rename)][int(r["page"])] = r
    return out


def compressed(d, rename):
    out = collections.defaultdict(set)
    detail = collections.defaultdict(list)
    for r in read_tsv(os.path.join(d, "gaps.tsv")):
        g = float(r["gap_ss"])
        lim = 8.0 if r["kind"] == "system" else 5.0
        if g < lim - 0.02:
            k = norm(r["key"], rename)
            out[k].add(int(r["page"]))
            detail[(k, int(r["page"]))].append(f"{r['kind']}{r['index']}@s{r['system']}={g:.3f}")
    return out, detail


def overruns(d, rename):
    out = []
    for r in read_tsv(os.path.join(d, "systems.tsv")):
        if float(r["excess"]) > 0.01:
            out.append((norm(r["key"], rename), int(r["page"]), int(r["system"]), float(r["excess"]), r["cls"], r["name"], r["src"]))
    return out


def midi(d, rename):
    notes = collections.defaultdict(list)
    for r in read_tsv(os.path.join(d, "midi.tsv")):
        notes[norm(r["key"], rename)].append(r)
    meta = collections.defaultdict(list)
    for r in read_tsv(os.path.join(d, "midimeta.tsv")):
        meta[norm(r["key"], rename)].append((r["track"], r["time"], r["type"], r["data"]))
    return notes, meta


def files(d):
    return {r["key"]: r["sha256"] for r in read_tsv(os.path.join(d, "files.tsv"))}


def line_of(src):
    parts = src.split(":")
    return ":".join(parts[:2]) if len(parts) >= 2 else src


def ckey(r, rename):
    return (norm(r["key"], rename), f"{r['clsA']}:{r['nameA']}", f"{r['clsB']}:{r['nameB']}", line_of(r["head"]))


def normal(r):
    """Bracket and brace tips at the junction with their vertical line."""
    return "brtip" in (r["clsA"], r["clsB"])


def contacts(d):
    return [r for r in read_tsv(os.path.join(d, "contacts.tsv")) if r["contact"] == "1" and not normal(r)]


def near(d):
    return [r for r in read_tsv(os.path.join(d, "contacts.tsv")) if r["contact"] == "0"]


def kinds(rows):
    c = collections.Counter(f"{r['clsA']}:{r['nameA']}x{r['clsB']}:{r['nameB']}" for r in rows)
    return "; ".join(f"{k} {v}" for k, v in sorted(c.items()))


def main():
    states = json.load(open(sys.argv[1]))
    rep, out = sys.argv[2], sys.argv[3]
    os.makedirs(os.path.join(out, "rows"), exist_ok=True)
    S = open(os.path.join(out, "summary.txt"), "w")
    for st in states:
        d = os.path.join(rep, st["state"])
        ren = st.get("rename") or {}
        print(f"=== {st['state']} {st['sha'][:9]} {st['piece']}" + (f" patch {st['patch']}" if st.get("patch") else ""), file=S)
        print(f"status: {status(d)}", file=S)
        rows = contacts(d)
        pg = pages(d, ren)
        cp, cdet = compressed(d, ren)
        print("pages: " + ", ".join(f"{k} {len(v)}" for k, v in sorted(pg.items())), file=S)
        print("compressed: " + ", ".join(f"{k} {sorted(v)}" for k, v in sorted(cp.items()) if v), file=S)
        for (k, p), det in sorted(cdet.items()):
            print(f"  {k} p{p}: {' '.join(det)}", file=S)
        ov = overruns(d, ren)
        print(f"overruns: {len(ov)}", file=S)
        for o in ov:
            print(f"  {o[0]} p{o[1]} s{o[2]} {o[3]:.3f} {o[4]} {o[5]} {o[6]}", file=S)
        outside = read_tsv(os.path.join(d, "outside.tsv"))
        print(f"outside: {len(outside)} " + kinds([dict(clsA=r['cls'], nameA=r['name'], clsB='', nameB='') for r in outside]), file=S)
        w = warnings(d)
        print(f"warnings: {len(w)}", file=S)
        for line, n in collections.Counter(w).most_common():
            print(f"  {n} x {line}", file=S)
        print(f"contacts: {len(rows)} ({kinds(rows)})", file=S)
        print(f"near misses: {len(near(d))}", file=S)
        par = st.get("parent")
        if par:
            pd = os.path.join(rep, par)
            pren = st.get("parent_rename") or {}
            print(f"--- against {par}: status {status(pd)}", file=S)
            wa, wb = collections.Counter(warnings(pd)), collections.Counter(w)
            for k in sorted(set(wa) | set(wb)):
                if wa[k] != wb[k]:
                    print(f"  warning {wa[k]} -> {wb[k]}: {k}", file=S)
            fa, fb = files(pd), files(d)
            print(f"  files only parent {sorted(set(fa) - set(fb))}", file=S)
            print(f"  files only state {sorted(set(fb) - set(fa))}", file=S)
            print(f"  files differing: {sorted(k for k in fb if k in fa and fa[k] != fb[k])}", file=S)
            ppg = pages(pd, pren)
            pcp, _ = compressed(pd, pren)
            for k in sorted(set(ppg) | set(pg)):
                na, nb = len(ppg.get(k, {})), len(pg.get(k, {}))
                ch = [p for p in pg.get(k, {}) if p in ppg.get(k, {}) and ppg[k][p]["render_md5"] != pg[k][p]["render_md5"]]
                if na != nb or ch:
                    print(f"  pages {k}: {na} -> {nb}, rendering changed on {ch}", file=S)
                if pcp.get(k, set()) != cp.get(k, set()):
                    print(f"  compressed {k}: {sorted(pcp.get(k, set()))} -> {sorted(cp.get(k, set()))}", file=S)
            na_, ma_ = midi(pd, pren)
            nb_, mb_ = midi(d, ren)
            for k in sorted(set(na_) | set(nb_)):
                A = collections.Counter((r["track"], r["channel"], r["note"], r["on"]) for r in na_.get(k, []))
                B = collections.Counter((r["track"], r["channel"], r["note"], r["on"]) for r in nb_.get(k, []))
                Ad = collections.Counter((r["track"], r["channel"], r["note"], r["on"], r["off"], r["velocity"]) for r in na_.get(k, []))
                Bd = collections.Counter((r["track"], r["channel"], r["note"], r["on"], r["off"], r["velocity"]) for r in nb_.get(k, []))
                Al = collections.Counter((r["track"], r["channel"], r["note"], r["on"], r["off"]) for r in na_.get(k, []))
                Bl = collections.Counter((r["track"], r["channel"], r["note"], r["on"], r["off"]) for r in nb_.get(k, []))
                if A != B or Ad != Bd:
                    print(f"  midi {k}: notes {sum(A.values())} -> {sum(B.values())}, pitch/onset diff {sum(((A - B) + (B - A)).values())}, "
                          f"+length {sum(((Al - Bl) + (Bl - Al)).values())}, +velocity {sum(((Ad - Bd) + (Bd - Ad)).values())}", file=S)
            for k in sorted(set(ma_) | set(mb_)):
                A, B = collections.Counter(ma_.get(k, [])), collections.Counter(mb_.get(k, []))
                if A != B:
                    diff = list((A - B).elements())[:6], list((B - A).elements())[:6]
                    print(f"  midimeta {k}: {sum(A.values())} -> {sum(B.values())}; only parent {sum((A - B).values())} {diff[0]}; "
                          f"only state {sum((B - A).values())} {diff[1]}", file=S)
            prow = contacts(pd)
            ia = collections.defaultdict(list)
            for r in prow:
                ia[ckey(r, pren)].append(r)
            ib = collections.defaultdict(list)
            for r in rows:
                ib[ckey(r, ren)].append(r)
            removed, added = [], []
            for k in set(ia) | set(ib):
                la, lb = ia.get(k, []), ib.get(k, [])
                if len(la) > len(lb):
                    removed += la[len(lb):]
                elif len(lb) > len(la):
                    added += lb[len(la):]
            print(f"  contacts {len(prow)} -> {len(rows)}; removed {len(removed)} ({kinds(removed)}); added {len(added)} ({kinds(added)})", file=S)
            for tag, rs in (("removed", removed), ("added", added)):
                for r in sorted(rs, key=lambda r: (r["key"], int(r["page"]))):
                    print(f"    {tag} {norm(r['key'], ren if tag == 'added' else pren)} p{r['page']} {r['clsA']}:{r['nameA']} x {r['clsB']}:{r['nameB']} "
                          f"head {r['head']} A {r['srcA']} B {r['srcB']} area {r['area']} dist {r['dist']}", file=S)
            pnear = near(pd)
            print(f"  near misses {len(pnear)} -> {len(near(d))}", file=S)
            pov = overruns(pd, pren)
            if [o[:4] for o in pov] != [o[:4] for o in ov]:
                print(f"  overruns {len(pov)} -> {len(ov)}", file=S)
        print(file=S)
    S.close()


if __name__ == "__main__":
    main()
