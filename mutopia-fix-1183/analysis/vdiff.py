# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Compare the kept contacts of a head and a variant by paper, file, class,
# and source lines, mapping each variant line to its head line through the
# patched files, and print what the variant removes and adds.
#   vdiff2.py HEAD.tsv VARIANT.tsv HEADPIECE VARPIECE [CAT]
import sys, csv, collections, difflib, os

hp, vp = sys.argv[3], sys.argv[4]
maps = {}


def vline(path, line):
    if path not in maps:
        a = os.path.join(hp, path)
        b = os.path.join(vp, path)
        m = {}
        if os.path.exists(a) and os.path.exists(b):
            A = open(a, encoding="utf-8", errors="replace").read().splitlines()
            B = open(b, encoding="utf-8", errors="replace").read().splitlines()
            for tag, i1, i2, j1, j2 in difflib.SequenceMatcher(None, A, B, autojunk=False).get_opcodes():
                for k in range(j2 - j1):
                    m[j1 + k + 1] = i1 + min(k, max(i2 - i1 - 1, 0)) + 1
        maps[path] = m
    return maps[path].get(line, line)


def norm(src, variant):
    if src in ("-", "") or src.startswith("/nix/"):
        return src.split(":")[0] if src.startswith("/nix/") else src
    p = src.split(":")
    if len(p) < 2:
        return src
    path, line = p[0], int(p[1])
    if variant:
        line = vline(path, line)
    return f"{path}:{line}"


def load(p, variant):
    c = collections.Counter()
    ex = {}
    for r in csv.DictReader(open(p), delimiter="\t"):
        paper = "a4" if "-a4-" in r["key"] else "let"
        f = r["key"].split("/", 1)[1]
        LONG = ("staff", "bar", "ledger", "brtip")
        a = "" if r["clsA"] in LONG else norm(r["srcA"], variant)
        b = "" if r["clsB"] in LONG else norm(r["srcB"], variant)
        k = (paper, f, r["cat"], a, b)
        c[k] += 1
        ex.setdefault(k, r)
    return c, ex


h, hx = load(sys.argv[1], False)
v, vx = load(sys.argv[2], True)
rem, add = h - v, v - h
for name, d, x in (("removed", rem, hx), ("added", add, vx)):
    bycat = collections.Counter()
    for k, n in d.items():
        bycat[(k[0], k[2])] += n
    print(name, sum(d.values()), dict(sorted(bycat.items())))
    if len(sys.argv) > 5:
        for k, n in sorted(d.items()):
            if sys.argv[5] in k[2]:
                r = x[k]
                print("  ", n, k[0], k[1], "p" + r["page"], k[2], r["nameA"], r["nameB"], k[3], k[4], r["x0"], r["y0"])
