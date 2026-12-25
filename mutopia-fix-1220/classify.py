# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: classify.py CONTACTS.tsv PIECEDIR OUT.tsv
#
# Sorts the contacts of measure.py for one state into collisions and
# contacts that the notation draws on purpose or that are normal.  A
# contact is a distance of 0 or a shared area; a pair within the tolerance
# of geom.py but apart is left out.  Each row is a pair of objects: a
# glyph (each glyph of a text or number is one object), a staff line, a
# ledger line, a stem, a beam, a slur or tie, or another drawn line.  On
# purpose are the tips of a system bracket on its line (brtip x stem); the
# bar of a multi-measure rest on its end lines and on the staff line that
# it covers (diag x stem, diag x staff, for a diag more than four times as
# wide as it is high, which a hook of a tuplet bracket is not); a hook of
# a tuplet bracket on its own arm, a short horizontal line that geom.py
# may take for a ledger line (diag x ledger or hline, with one source for
# both and an end of the hook on the arm); a digit on an inner staff line
# (a line other than the top and bottom ones); and two note heads
# of one column merged at one place, a second apart side by side, or a
# third apart one above the other.  A digit on the top or bottom line of
# its staff, from inside or outside, any other glyph on any staff line,
# and any other pair of note heads that overlap are collisions.
# Everything else is a collision.  Writes the collisions to OUT.tsv, with
# the paper, the file, the page, the class, the sources, and the source
# text, and to OUT.raw.tsv with the columns of CONTACTS.tsv for crops.py,
# and prints a count by class and source.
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


def staff_line(r, data):
    """Whether the staff line of the row is an outer line of its staff, and
    whether the glyph's centre lies outside the staff."""
    line, glyph = (r["bboxA"], r["bboxB"]) if r["clsA"] == "staff" else (r["bboxB"], r["bboxA"])
    lx0, ly0, lx1, ly1 = bbox(line)
    gx0, gy0, gx1, gy1 = bbox(glyph)
    ly, gy, gx = (ly0 + ly1) / 2, (gy0 + gy1) / 2, (gx0 + gx1) / 2
    for s in staves(data, r["key"], int(r["page"])):
        if not s["x0"] - 1 <= gx <= s["x1"] + 1:
            continue
        if not any(abs(ly - y) < 0.3 for y in s["lines"]):
            continue
        outer = abs(ly - s["top"]) < 0.3 or abs(ly - s["bottom"]) < 0.3
        outside = gy < s["top"] or gy > s["bottom"]
        return ("outer" if outer else "inner"), ("outside" if outside else "inside")
    return "nostaff", "nostaff"


GLYPHS = {"text", "digit", "fing", "dyn", "other"}


def heads(r):
    """Normal placement of two touching note heads, or None."""
    a, b = bbox(r["bboxA"]), bbox(r["bboxB"])
    wa, wb = a[2] - a[0], b[2] - b[0]
    h = min(a[3] - a[1], b[3] - b[1])
    dx = abs((a[0] + a[2]) - (b[0] + b[2])) / 2
    dy = abs((a[1] + a[3]) - (b[1] + b[3])) / 2
    if dx < 0.2 * min(wa, wb) and dy < 0.2 * h:
        return "merged unison"
    if 0.3 * h <= dy <= 0.7 * h and dx >= 0.8 * (wa + wb) / 2:
        return "second side by side"
    if 0.8 * h <= dy <= 1.2 * h and dx < 0.3 * min(wa, wb):
        return "third one above the other"
    return None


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
        if "staff" in pair and (set(pair) - {"staff"}) <= GLYPHS and pair != ("staff", "staff"):
            g = r["nameB"] if r["clsA"] == "staff" else r["nameA"]
            gc = r["clsB"] if r["clsA"] == "staff" else r["clsA"]
            digit = gc in ("digit", "fing") or g in geom.DIGITS
            line, where = staff_line(r, data)
            if digit and line == "inner":
                purpose[f"{kind} digit on inner line"] += 1
                continue
            kind += f" {line} {where}"
        if pair == ("head", "head"):
            n = heads(r)
            if n:
                purpose[f"headxhead {n}"] += 1
                continue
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
