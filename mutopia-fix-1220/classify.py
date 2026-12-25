# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: classify.py CONTACTS.tsv PIECEDIR OUT.tsv
#
# Sorts the contacts of measure.py for one state into collisions and
# contacts that the notation draws on purpose.  A contact is a distance of
# 0 or a shared area; a pair within the tolerance of geom.py but apart is
# left out.  On purpose are the tips of a system bracket on its line
# (brtip x stem); the bar of a multi-measure rest on its end lines and on
# the staff line that it covers (diag x stem, diag x staff, for a diag
# more than four times as wide as it is high, which a hook of a tuplet
# bracket is not); a hook of a tuplet bracket on its own arm, a short
# horizontal line that geom.py may take for a ledger line (diag x ledger
# or hline, with one source for both and an end of the hook on the arm);
# and a digit whose centre lies within the staff on a staff line.  A
# digit whose centre lies outside the staff on its top or bottom line,
# such as a tuplet number set on the staff from above or below, is a
# collision.  Everything else is a collision.  Writes the collisions to
# OUT.tsv, with the paper, the file, the page, the class, the sources,
# and the source text, and to OUT.raw.tsv with the columns of
# CONTACTS.tsv for crops.py, and prints a count by class and source.
import sys
import os
import io
import csv
import zipfile
import collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geom

PURPOSE = {("brtip", "stem"), ("diag", "stem"), ("diag", "staff")}


def pdfs(piecedir):
    out = {}
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if f.endswith(".pdf"):
            out[f] = open(p, "rb").read()
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in z.namelist():
                    if m.endswith(".pdf"):
                        out[f"{f}/{m}"] = z.read(m)
    return out


STAVES = {}


def staves(data, key, page):
    if (key, page) not in STAVES:
        doc = pymupdf.open(stream=data[key], filetype="pdf")
        STAVES[(key, page)] = geom.staff_lines(doc[page - 1].get_drawings())
        doc.close()
    return STAVES[(key, page)]


def bbox(s):
    return [float(v) for v in s.split(",")]


def wide(b):
    x0, y0, x1, y1 = bbox(b)
    return x1 - x0 > 4 * (y1 - y0)


def joint(r):
    """True for a hook of a tuplet bracket on its own arm."""
    if r["srcA"] != r["srcB"] or r["srcA"] == "-":
        return False
    if r["clsA"] == "diag" and r["clsB"] in ("ledger", "hline"):
        d, a = bbox(r["bboxA"]), bbox(r["bboxB"])
    elif r["clsB"] == "diag" and r["clsA"] in ("ledger", "hline"):
        d, a = bbox(r["bboxB"]), bbox(r["bboxA"])
    else:
        return False
    at_end = d[0] - 1 <= a[0] <= d[2] + 1 or d[0] - 1 <= a[2] <= d[2] + 1
    return at_end and a[1] >= d[1] - 0.5 and a[3] <= d[3] + 0.8


def outer_digit(r, data):
    """Where the digit lies against the staff of the line it touches."""
    line, digit = (r["bboxA"], r["bboxB"]) if r["clsA"] == "staff" else (r["bboxB"], r["bboxA"])
    lx0, ly0, lx1, ly1 = bbox(line)
    dx0, dy0, dx1, dy1 = bbox(digit)
    ly, dy, dx = (ly0 + ly1) / 2, (dy0 + dy1) / 2, (dx0 + dx1) / 2
    for s in staves(data, r["key"], int(r["page"])):
        if not s["x0"] - 1 <= dx <= s["x1"] + 1:
            continue
        if not any(abs(ly - y) < 0.3 for y in s["lines"]):
            continue
        outer = abs(ly - s["top"]) < 0.3 or abs(ly - s["bottom"]) < 0.3
        outside = dy < s["top"] or dy > s["bottom"]
        return "outside" if outer and outside else "inside"
    return "nostaff"


def main():
    rows = list(csv.DictReader(open(sys.argv[1]), delimiter="\t"))
    data = pdfs(sys.argv[2])
    out = open(sys.argv[3], "w")
    raw = open(sys.argv[3].removesuffix(".tsv") + ".raw.tsv", "w")
    print("\t".join(rows[0].keys()) if rows else "", file=raw)
    cols = ["paper", "file", "page", "kind", "nameA", "nameB", "dist", "area", "srcA", "srcB", "textA", "textB"]
    print("\t".join(cols), file=out)
    count = collections.Counter()
    purpose = collections.Counter()
    for r in rows:
        if float(r["dist"]) > 0 and float(r["area"]) == 0:
            purpose["apart"] += 1
            continue
        pair = (r["clsA"], r["clsB"])
        kind = f"{r['clsA']}x{r['clsB']}"
        if pair in PURPOSE and (pair[0] != "diag" or wide(r["bboxA"])):
            purpose[kind] += 1
            continue
        if joint(r):
            purpose["bracket joint"] += 1
            continue
        if {"staff", "text"} == set(pair):
            where = outer_digit(r, data)
            if where != "outside":
                purpose[f"{kind} {where}"] += 1
                continue
            kind += " outside"
        paper, file = r["key"].split("-pdfs.zip/") if "-pdfs.zip/" in r["key"] else ("-", r["key"])
        paper = paper.rsplit("-", 1)[-1]
        src = lambda s: s.split("/", 1)[-1] if s != "-" else s
        print("\t".join([paper, file, r["page"], kind, r["nameA"], r["nameB"], r["dist"], r["area"],
                         src(r["srcA"]), src(r["srcB"]), r["textA"], r["textB"]]), file=out)
        print("\t".join(r.values()), file=raw)
        count[(kind, src(r["srcA"]).rsplit(":", 1)[0], src(r["srcB"]).rsplit(":", 1)[0])] += 1
    out.close()
    raw.close()
    print("left out:", ", ".join(f"{k} {v}" for k, v in sorted(purpose.items())))
    for (kind, a, b), n in sorted(count.items(), key=lambda x: (x[0][1], x[0][0])):
        print(f"{n:3} {kind:24} {a} {b}")


if __name__ == "__main__":
    main()
