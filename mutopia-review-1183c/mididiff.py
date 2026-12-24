# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: mididiff.py A B [map...]: MIDI note differences of two report dirs
import sys, csv, collections
def rd(d, mp):
    o = collections.defaultdict(list)
    for r in csv.DictReader(open(d + "/midi.tsv"), delimiter="\t"):
        k = r["key"]
        for a, b in mp: k = k.replace(a, b)
        o[k].append(r)
    return o
mp = [tuple(x.split("=")) for x in sys.argv[3:]]
A, B = rd(sys.argv[1], mp), rd(sys.argv[2], mp)
for k in sorted(set(A) | set(B)):
    f = lambda rs, full: collections.Counter((r["track"], r["channel"], r["note"], r["on"]) + ((r["off"], r["velocity"]) if full else ()) for r in rs)
    a, b = f(A.get(k, []), 0), f(B.get(k, []), 0)
    af, bf = f(A.get(k, []), 1), f(B.get(k, []), 1)
    if k not in A or k not in B:
        print("only", "A" if k in A else "B", k); continue
    if a != b or af != bf:
        print(k, "onset/pitch diff", sum(((a-b)+(b-a)).values()), "full diff", sum(((af-bf)+(bf-af)).values()))
print("keys", len(A), len(B))
