# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Pairs the toe and heel marks of each published PDF with those of the PDF
# of the same name engraved now, in reading order (ped.py output), and
# prints for each PDF the number of marks, how many print on the side of
# the published mark, and the pairs of glyphs.  Fails when a PDF has
# another number of marks, a mark of another kind, or one on another side.
# Usage: pedsides.py PUB.TSV NEW.TSV
import collections, sys


def load(path):
    out = collections.defaultdict(list)
    for line in open(path):
        c = line.rstrip("\n").split("\t")
        out[c[0].rsplit("/", 1)[-1]].append(c)
    return out


pub, new = load(sys.argv[1]), load(sys.argv[2])
bad = 0
total = collections.Counter()
for pdf in sorted(pub):
    a, b = pub[pdf], new.get(pdf, [])
    kind = lambda g: "heel" if "heel" in g else "toe"
    same = sum(x[6] == y[6] for x, y in zip(a, b))
    kinds = sum(kind(x[7]) != kind(y[7]) for x, y in zip(a, b))
    glyphs = collections.Counter((x[7], y[7]) for x, y in zip(a, b))
    ok = len(a) == len(b) and same == len(a) and not kinds
    bad += not ok
    total["marks"] += len(a); total["same side"] += same
    print(f"{pdf}: {len(a)} published marks, {len(b)} now, {same} on the same side,"
          f" {kinds} of another kind{'' if ok else '  FAIL'}")
    for (g, h), n in sorted(glyphs.items()):
        print(f"  {n:4d} {g} -> {h}")
for pdf in sorted(set(new) - set(pub)):
    print(f"{pdf}: no published PDF  FAIL"); bad += 1
print(f"all: {total['marks']} published marks, {total['same side']} on the same side, {bad} PDFs failing")
sys.exit(1 if bad else 0)
