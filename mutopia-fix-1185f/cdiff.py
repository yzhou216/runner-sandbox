# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Usage: cdiff.py [--rotated] A.tsv B.tsv -- contacts only in A (<) and only in B (>),
# compared by PDF, page, category, names, and refs (not by position or area)
import sys, re, collections, subprocess
args = sys.argv[1:]
rot = args[0] == "--rotated"
if rot: args = args[1:]
here = __file__.rsplit("/", 1)[0]
def load(p):
    out = subprocess.run([sys.executable, "-I", here + "/rows.py"] + (["--rotated"] if rot else []) + [p], capture_output=True, text=True, check=True).stdout
    rows = [l.split("\t") for l in out.splitlines()]
    return collections.Counter((r[0], r[1], r[2], r[4], r[5]) for r in rows), rows
a, ra = load(args[0]); b, rb = load(args[1])
print(f"{args[0]}: {sum(a.values())} contacts; {args[1]}: {sum(b.values())} contacts")
for k in sorted(set(a) | set(b)):
    if a[k] > b[k]: print("<", a[k] - b[k], *k, sep="\t")
    if b[k] > a[k]: print(">", b[k] - a[k], *k, sep="\t")
