# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: sample.py CONTACTS.tsv K > ROWS.tsv
#
# Writes up to K contacts of each pair of classes of CONTACTS.tsv, only
# those at distance 0 or with a shared area, taken from as many files and
# pages as possible, for crops.py.
import sys
import csv
import collections

path, k = sys.argv[1], int(sys.argv[2])
rows = [r for r in csv.DictReader(open(path), delimiter="\t")
        if float(r["area"]) > 0 or float(r["dist"]) == 0]
by = collections.defaultdict(list)
for r in rows:
    by[(r["clsA"], r["clsB"])].append(r)
out = []
for key in sorted(by):
    seen = set()
    rs = by[key]
    pick = []
    for r in rs:
        f = (r["key"].split("/")[-1], r["page"])
        if f not in seen:
            seen.add(f)
            pick.append(r)
        if len(pick) == k:
            break
    for r in rs:
        if len(pick) >= k:
            break
        if r not in pick:
            pick.append(r)
    out += pick
if out:
    w = csv.DictWriter(sys.stdout, fieldnames=list(out[0].keys()), delimiter="\t", lineterminator="\n")
    w.writeheader()
    w.writerows(out)
