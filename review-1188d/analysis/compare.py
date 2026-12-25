# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare two state reports: compare.py DIR_A DIR_B [--contacts-all]"""
import json, os, re, sys, glob
from collections import Counter, defaultdict

def rel(o):
    if o in ("-", None):
        return "-"
    o = re.sub(r"^.*?-lys/", "", o)
    o = o.replace("Charpentier/Opera/DavidEtJonathas/", "").replace("Rameau/Opera/HippolyteEtAricie/", "")
    return o

def staves_merged(sys_rec):
    # Pieces of one staff at one height in one system (a restarted staff) count once
    out = []
    for m, sp, r, st in zip(sys_rec["mids"], sys_rec["spacing"], sys_rec["rel_ss"], sys_rec["staff"]):
        if any(st == o[3] and abs(m - o[0]) < 0.5 for o in out):
            continue
        out.append((m, sp, r, st))
    return sorted((m, sp, r) for m, sp, r, st in out)

def compressed(scan, thr_staff=5.0, thr_sys=4.0, tol=0.02):
    # Any two vertically consecutive staves of a page, within one system or across systems, with an outer-line gap under thr_staff staff spaces
    vals = sorted(sp / r for s in scan["systems"] for sp, r in zip(s["spacing"], s["rel_ss"]) if sp > 0 and abs(r - 1) < 1e-6)
    ss = vals[len(vals) // 2] if vals else 1
    bypage = defaultdict(list)
    for s in scan["systems"]:
        for m, sp in zip(s["mids"], s["spacing"]):
            bypage[s["page"]].append((m, sp))
    pages, mins = set(), {}
    for p, l in bypage.items():
        l.sort(); m2 = []
        for e in l:
            if m2 and abs(e[0] - m2[-1][0]) < 0.5:
                continue
            m2.append(e)
        for (m1, sp1), (mm, sp2) in zip(m2, m2[1:]):
            gap = (mm - m1 - 2 * sp1 - 2 * sp2) / ss
            mins[p] = min(mins.get(p, 99), gap)
            if gap < thr_staff - tol:
                pages.add(p)
    return sorted(pages), [], mins

NORMAL = {("SpanBar", "SpanBar"), ("StaffSymbol", "SystemStartBracket"), ("SystemStartBracket", "SystemStartBracket"),
          ("SystemStartBar", "SystemStartBracket"), ("BarLine", "Tie"), ("SpanBar", "Tie"), ("BarLine", "Slur"), ("Slur", "SpanBar")}

def load(d):
    r = {"md5": {}, "pages": {}, "scan": {}, "logs": {}, "midi": {}}
    if os.path.exists(f"{d}/md5.txt"):
        for line in open(f"{d}/md5.txt"):
            h, f = line.split()
            r["md5"][f[2:]] = h
    if os.path.exists(f"{d}/pages.txt"):
        for line in open(f"{d}/pages.txt"):
            t = line.split()
            if len(t) >= 2 and t[1].isdigit():
                r["pages"][t[0]] = int(t[1])
    for f in glob.glob(f"{d}/color/*/*.scan.json"):
        paper = f.split("/")[-2]; name = os.path.basename(f)[:-10]
        r["scan"][(paper, name)] = json.load(open(f))
    for f in glob.glob(f"{d}/logs/plain-*.log"):
        r["logs"][os.path.basename(f)[6:-4]] = open(f, errors="replace").read()
    for paper in ("a4", "letter"):
        p = f"{d}/midi-{paper}.json"
        if os.path.exists(p):
            r["midi"][paper] = json.load(open(p))
    return r

def warnings(text):
    c = Counter()
    for line in text.splitlines():
        if re.search(r"(warning|error|WARNING|programming error|status)", line):
            msg = re.sub(r"^.*?:\d+:\d+: ", "", line)
            msg = re.sub(r"#\{ g\d+\}#", "g", msg)
            c[msg.strip()] += 1
    return c

def contact_key(c):
    return (c["a"], c["b"], rel(c["oa"]), rel(c["ob"]), rel(c["near_head"]))

def overrun_pages(scan, names=None):
    by = defaultdict(set); mx = defaultdict(float)
    for o in scan["overrun"]:
        by[o["name"]].add(o["page"]); mx[o["name"]] = max(mx[o["name"]], o["excess"])
    return by, mx

def main():
    A, B = sys.argv[1], sys.argv[2]
    ra, rb = load(A), load(B)
    print(f"### {os.path.basename(A)} -> {os.path.basename(B)}")
    files = sorted(set(ra["md5"]) | set(rb["md5"]))
    same = [f for f in files if ra["md5"].get(f) == rb["md5"].get(f)]
    diff = [f for f in files if ra["md5"].get(f) != rb["md5"].get(f)]
    pdfd = [f for f in diff if f.endswith(".pdf")]; midd = [f for f in diff if not f.endswith(".pdf")]
    print(f"identical files: {len(same)}; differing PDFs: {pdfd}; differing MIDI: {len(midd)} {midd[:8]}")
    for f in sorted(set(ra["pages"]) | set(rb["pages"])):
        if ra["pages"].get(f) != rb["pages"].get(f):
            print(f"  pages {f}: {ra['pages'].get(f)} -> {rb['pages'].get(f)}")
    for k in sorted(set(ra["logs"]) | set(rb["logs"])):
        wa, wb = warnings(ra["logs"].get(k, "")), warnings(rb["logs"].get(k, ""))
        if wa != wb:
            ks = set(wa) | set(wb)
            for m in sorted(ks):
                if wa[m] != wb[m]:
                    print(f"  warn {k}: {wa[m]} -> {wb[m]}  {m[:150]}")
    for paper in ("a4", "letter"):
        ma, mb = ra["midi"].get(paper, {}), rb["midi"].get(paper, {})
        nd = [f for f in set(ma) | set(mb) if (ma.get(f) or {}).get("notes_sha") != (mb.get(f) or {}).get("notes_sha")]
        if nd:
            print(f"  MIDI notes differ ({paper}): {sorted(nd)[:10]}")
            for f in sorted(nd)[:5]:
                na = Counter(map(tuple, (ma.get(f) or {}).get("notes", []))); nb = Counter(map(tuple, (mb.get(f) or {}).get("notes", [])))
                print(f"     {f}: only A {sum((na-nb).values())}, only B {sum((nb-na).values())}")
    for key in sorted(set(ra["scan"]) | set(rb["scan"])):
        sa, sb = ra["scan"].get(key), rb["scan"].get(key)
        if not sa or not sb:
            print(f"  scan {key}: missing in {'A' if not sa else 'B'}"); continue
        ca, sya, _ = compressed(sa); cb, syb, _ = compressed(sb)
        hdr = f"  [{key[0]} {key[1]}] pages {sa['pages']}->{sb['pages']} contacts {len(sa['contacts'])}->{len(sb['contacts'])}"
        print(hdr)
        if ca != cb or sya != syb:
            print(f"     compressed staff-gap: {ca} ({len(ca)}) -> {cb} ({len(cb)});  system-gap-only: {sya} -> {syb}")
        else:
            print(f"     compressed same: {ca} ({len(ca)}); system-gap-only {sya}")
        if sa["pages"] == sb["pages"]:
            dp = [i + 1 for i, (x, y) in enumerate(zip(sa["sig"], sb["sig"])) if x != y]
            print(f"     pages differing: {dp[:40]}{' ...' if len(dp) > 40 else ''}")
            for pg in dp[:6]:
                ha, hb = sa["heads"][pg - 1], sb["heads"][pg - 1]
                ga, gb = defaultdict(list), defaultdict(list)
                for o, x, y in ha: ga[o].append((x, y))
                for o, x, y in hb: gb[o].append((x, y))
                mdx = mdy = 0.0; unmatched = 0
                for o in set(ga) | set(gb):
                    la, lb = sorted(ga[o]), sorted(gb[o])
                    if len(la) != len(lb):
                        unmatched += abs(len(la) - len(lb)); continue
                    for (x1, y1), (x2, y2) in zip(la, lb):
                        mdx = max(mdx, abs(x2 - x1)); mdy = max(mdy, abs(y2 - y1))
                print(f"       p.{pg}: {len(ha)}->{len(hb)} heads, max |dx| {mdx:.3f} |dy| {mdy:.3f} pt, unmatched {unmatched}")
        else:
            dp = next((i + 1 for i, (x, y) in enumerate(zip(sa["sig"], sb["sig"])) if x != y), None)
            print(f"     first differing page: {dp}")
        sa["contacts"] = [c for c in sa["contacts"] if (c["a"], c["b"]) not in NORMAL]; sb["contacts"] = [c for c in sb["contacts"] if (c["a"], c["b"]) not in NORMAL]
        ka = Counter(contact_key(c) for c in sa["contacts"]); kb = Counter(contact_key(c) for c in sb["contacts"])
        pa = defaultdict(list); pb = defaultdict(list)
        for c in sa["contacts"]: pa[contact_key(c)].append(c["page"])
        for c in sb["contacts"]: pb[contact_key(c)].append(c["page"])
        gone = ka - kb; new = kb - ka
        if gone or new:
            print(f"     contacts gone {sum(gone.values())}, new {sum(new.values())}")
            for k, n in sorted(gone.items()):
                print(f"       - {n}x {k[0]}/{k[1]} {k[2]} | {k[3]} | head {k[4]} p.{pa[k]}")
            for k, n in sorted(new.items()):
                print(f"       + {n}x {k[0]}/{k[1]} {k[2]} | {k[3]} | head {k[4]} p.{pb[k]}")
        oa, xa = overrun_pages(sa); ob, xb = overrun_pages(sb)
        for nm in sorted(set(oa) | set(ob)):
            if oa[nm] != ob[nm] or abs(xa[nm] - xb[nm]) > 0.01:
                print(f"     overrun {nm}: {len(oa[nm])} pages (max {xa[nm]:.2f}) -> {len(ob[nm])} pages (max {xb[nm]:.2f})")
        if sa.get("edge") or sb.get("edge"):
            print(f"     edge ink: {len(sa.get('edge', []))} -> {len(sb.get('edge', []))}")

if __name__ == "__main__":
    main()
