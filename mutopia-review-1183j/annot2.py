# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: annot2.py REPORT ORIGDIR NAME
#
# Gives each contact of REPORT/contacts.tsv (measure.py) the source of
# each of its two objects from REPORT/links.tsv (links.py): the link whose
# rectangle overlaps the object's bounding box most (as intersection over
# union), the nearest link, and, for an accidental, the nearest link to
# its right at the same height.  A link names a line of the converted
# copy in REPORT/converted/NAME; each is mapped to the line of the file
# in ORIGDIR, the piece in the repository, by aligning the two files, and
# given the source text at its column.  Writes REPORT/contacts_obj.tsv.
# Also writes REPORT/curvestaff_obj.tsv the same way for curvestaff.tsv.
import csv
import difflib
import math
import os
import re
import sys
import collections


def read(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f, delimiter="\t"))


class Mapper:
    def __init__(self, conv_root, orig_root):
        self.conv_root, self.orig_root, self.cache = conv_root, orig_root, {}

    def lines(self, root, rel):
        p = os.path.join(root, rel)
        try:
            return open(os.path.realpath(p), errors="replace").read().split("\n")
        except OSError:
            return None

    def get(self, rel):
        if rel not in self.cache:
            conv = self.lines(self.conv_root, rel)
            orig = self.lines(self.orig_root, rel)
            m = {}
            if conv is not None and orig is not None:
                sm = difflib.SequenceMatcher(None, conv, orig, autojunk=False)
                for tag, i1, i2, j1, j2 in sm.get_opcodes():
                    for k in range(i1, i2):
                        if tag == "equal" or (i2 - i1) == (j2 - j1):
                            m[k + 1] = j1 + (k - i1) + 1
                        else:
                            m[k + 1] = min(j1 + (k - i1), max(j2 - 1, j1)) + 1
            self.cache[rel] = (conv, m)
        return self.cache[rel]

    def describe(self, rel, line, col):
        conv, m = self.get(rel)
        text = ""
        if conv is not None and 0 < line <= len(conv):
            text = conv[line - 1][col:col + 12]
        ol = m.get(line, line)
        return f"{rel}:{ol}:{col}", text.replace("\t", " ")


def parse_uri(uri, name):
    m = re.match(r"textedit://(.*):(\d+):(\d+)(?::\d+)?$", uri)
    if not m:
        return None
    path = m.group(1)
    i = path.find(f"/ly/{name}/")
    rel = path[i + len(f"/ly/{name}/"):] if i >= 0 else os.path.basename(path)
    return rel, int(m.group(2)), int(m.group(3))


def box(s):
    return tuple(float(v) for v in s.split(","))


def iou(a, b):
    ix = max(0, min(a[2], b[2]) - max(a[0], b[0]))
    iy = max(0, min(a[3], b[3]) - max(a[1], b[1]))
    inter = ix * iy
    ua = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - inter
    return inter / ua if ua > 0 else 0.0


def dist(a, b):
    dx = max(b[0] - a[2], 0, a[0] - b[2])
    dy = max(b[1] - a[3], 0, a[1] - b[3])
    return math.hypot(dx, dy)


def locate(o, cls, links):
    best = max(links, key=lambda l: iou(o, l[0]), default=None)
    bi = iou(o, best[0]) if best else 0
    near = min(links, key=lambda l: dist(o, l[0]), default=None)
    right = None
    if cls == "acc":
        cy = (o[1] + o[3]) / 2
        cands = [l for l in links if l[0][0] >= o[2] - 0.5 and l[0][1] - 2 <= cy <= l[0][3] + 2 and l[0][0] - o[2] < 15]
        right = min(cands, key=lambda l: l[0][0] - o[2], default=None)
    return best if bi >= 0.3 else None, bi, near, right


def main():
    rep, orig, name = sys.argv[1:4]
    mapper = Mapper(os.path.join(rep, "converted", name), orig)
    links = collections.defaultdict(list)
    for r in read(os.path.join(rep, "links.tsv")):
        p = parse_uri(r["uri"], name)
        if p is None:
            continue
        rect = (float(r["x0"]), float(r["y0"]), float(r["x1"]), float(r["y1"]))
        links[(r["key"], r["page"])].append((rect, p))
    for src, dst in (("contacts.tsv", "contacts_obj.tsv"), ("curvestaff.tsv", "curvestaff_obj.tsv")):
        rows = read(os.path.join(rep, src))
        with open(os.path.join(rep, dst), "w") as out:
            cols = ["key", "page", "clsA", "nameA", "clsB", "nameB", "area", "dist", "x0", "y0", "x1", "y1"]
            extra = []
            for s in ("A", "B"):
                extra += [f"src{s}", f"txt{s}", f"iou{s}", f"near{s}", f"neartxt{s}", f"right{s}", f"righttxt{s}"]
            print(*cols, *extra, "nearC", "neartxtC", sep="\t", file=out)
            for r in rows:
                ls = links[(r["key"], r["page"])]
                vals = []
                for s in ("A", "B"):
                    o = box(r[f"bbox{s}"])
                    best, bi, near, right = locate(o, r[f"cls{s}"], ls)
                    for l in (best,):
                        vals += list(mapper.describe(*l[1])) if l else ["", ""]
                    vals.append(f"{bi:.2f}")
                    for l in (near, right):
                        vals += list(mapper.describe(*l[1])) if l else ["", ""]
                c = (float(r["x0"]), float(r["y0"]), float(r["x1"]), float(r["y1"]))
                nc = min(ls, key=lambda l: dist(c, l[0]), default=None)
                vals += list(mapper.describe(*nc[1])) if nc else ["", ""]
                print(*(r[c] for c in cols), *vals, sep="\t", file=out)


if __name__ == "__main__":
    main()
