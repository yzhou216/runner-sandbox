# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Pairs the toe and heel marks of a published PDF with those of a new PDF
# of the same piece, in reading order (ped.py output), and prints for each
# the published side, the new side, the glyphs, and the source position of
# the new mark with the text there.
# Usage: pedpair.py PUB.TSV NEW.TSV ROOT
import collections, os, sys

def load(path):
    out = collections.defaultdict(list)
    for line in open(path):
        c = line.rstrip("\n").split("\t")
        name = c[0].removesuffix(".pdf").removesuffix("-a4").removesuffix("-let")
        out[name].append(c)
    return out

pub, new = load(sys.argv[1]), load(sys.argv[2])
root = sys.argv[3]
files = {}
for d, _, fs in os.walk(root):
    for f in fs:
        if f.endswith((".ly", ".ily")):
            files.setdefault(f, os.path.join(d, f))
bad = 0
for piece in sorted(pub):
    a, b = pub[piece], new.get(piece, [])
    if len(a) != len(b):
        print(f"{piece}: {len(a)} published marks, {len(b)} new", file=sys.stderr); bad += 1
    for x, y in zip(a, b):
        kind = lambda g: "heel" if "heel" in g else "toe"
        link = y[10].split(" ")[0] if len(y) > 10 else ""
        text = ""
        if link:
            f, ln, col = link.rsplit(":", 2)
            src = open(files[f], encoding="utf-8").read().split("\n")[int(ln) - 1]
            text = src[int(col):int(col) + 25]
        flag = "" if kind(x[7]) == kind(y[7]) else "KIND"
        if flag: bad += 1
        print(piece, x[1], x[11], kind(x[7]), y[11], kind(y[7]), link, repr(text), flag, sep="\t")
sys.exit(1 if bad else 0)
