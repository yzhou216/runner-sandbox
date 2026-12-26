# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: linkdump.py PIECEDIR CONTACTS.tsv
#
# For each contact of contacts.tsv that involves a digit, a dynamic, or a
# trill, writes the point-and-click links of its page whose rectangles lie
# within 4 staff spaces of that object, so that its source can be told by
# its own link or by the notes around it.
import sys
import os
import csv
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import measure

DIGITS = {"zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"}


def wanted(cls, name):
    return name in DIGITS or cls == "dyn" or name == "scripts.trill"


def main():
    piecedir, contacts = sys.argv[1:3]
    rows = list(csv.DictReader(open(contacts), delimiter="\t"))
    objs = {}
    for r in rows:
        for s in "AB":
            if wanted(r["cls" + s], r["name" + s]):
                objs.setdefault((r["key"], int(r["page"])), set()).add((r["cls" + s], r["name" + s], r["bbox" + s]))
    data = dict(measure.members(piecedir))
    print("key\tpage\tcls\tname\tbbox\tlink\trect")
    for (key, pno), os_ in sorted(objs.items()):
        doc = pymupdf.open(stream=data[key], filetype="pdf")
        links = measure.page_links(doc[pno - 1])
        for cls, name, bbox in sorted(os_):
            x0, y0, x1, y1 = map(float, bbox.split(","))
            m = 20.0
            for r, s in links:
                if r[2] < x0 - m or r[0] > x1 + m or r[3] < y0 - m or r[1] > y1 + m:
                    continue
                print(key, pno, cls, name, bbox, s, ",".join(f"{v:.2f}" for v in r), sep="\t")


main()
