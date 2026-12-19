# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# vcmp.py BASE.tsv VARIANT.tsv: collisions of the base that the variant
# lacks (gone) and collisions of the variant that the base lacks (new), by
# paper, page, class pair, and position within 2 points.  Leaves out the
# footer (glyph:TxT) and arpeggios.
import sys, os, re
SKIP = re.compile(r"glyph:TxT|arpeggio|stem-across-beam")


def load(p):
    out = []
    for line in open(p):
        f = line.rstrip("\n").split("\t")
        if len(f) < 6 or SKIP.search(f[2] + "|" + f[5]): continue
        paper = os.path.basename(f[0].split("::")[0])
        x0, y0, x1, y1 = map(float, f[4].split(","))
        out.append((paper, f[1], f[2], f[5], x0, y0, x1, y1, f[3]))
    return out


def match(a, bs):
    return any(a[0] == b[0] and a[1] == b[1] and a[2] == b[2] and abs(a[4] - b[4]) < 2 and abs(a[5] - b[5]) < 2 for b in bs)


base, var = load(sys.argv[1]), load(sys.argv[2])
gone = [a for a in base if not match(a, var)]
new = [b for b in var if not match(b, base)]
for tag, xs in (("gone", gone), ("new", new)):
    seen = []
    for x in xs:
        if any(x[:3] == s[:3] and abs(x[4] - s[4]) < 8 and abs(x[5] - s[5]) < 8 for s in seen): continue
        seen.append(x)
        print(f"{tag}\t{x[0]}\t{x[1]}\t{x[2]}\t{x[8]}\t{x[4]:.1f},{x[5]:.1f},{x[6]:.1f},{x[7]:.1f}\t{x[3][:50]}")
