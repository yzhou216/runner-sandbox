# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Count tuplet-number contacts with staff lines in one report directory.

Each contacts.tsv row of a staff line against a glyph whose token starts
with \\tuplet is one contact.  It touches an outer line when the line lies
within 0.3 pt of the top or bottom line of a staff of that page.
"""

import collections
import csv
import sys

d = sys.argv[1]


def rd(f):
    return list(csv.DictReader(open(f"{d}/{f}"), delimiter="\t"))


outer = collections.defaultdict(list)
for r in rd("systems.tsv"):
    outer[(r["key"], r["page"])] += [float(r["top"]), float(r["bottom"])]
for r in rd("gaps.tsv"):
    if r["kind"] == "staff":
        outer[(r["key"], r["page"])] += [float(r["y_upper"]), float(r["y_lower"])]

n_outer, n_inner, n_other = 0, 0, 0
files = collections.Counter()
for r in rd("contacts.tsv"):
    if r["clsA"] != "staff" or r["clsB"] != "text":
        continue
    tok = r["tokB"]
    if not tok.startswith("\\tuplet"):
        if r["nameB"] in ("two", "three", "four", "five", "six", "seven", "nine"):
            n_other += 1
        continue
    a = r["bboxA"].split(",")
    ly = (float(a[1]) + float(a[3])) / 2
    if any(abs(y - ly) < 0.3 for y in outer[(r["key"], r["page"])]):
        n_outer += 1
        files[r["key"].split("/")[-1]] += 1
    else:
        n_inner += 1
print(n_outer, n_inner, n_other, dict(files))
