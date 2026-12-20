#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Staff positions of the scores of pieces, and their comparison.

Usage: layout.py compare OLD NEW LIST
       layout.py gaps NATURAL PDF...

compare: OLD and NEW each hold a directory per piece, PIECE/, with the
scores as PDF files or *-pdfs.zip archives.  LIST names the pieces, one
per line.  For each score, prints whether the staves of every page are
at the same positions, to 0.01 pt, or the pages that differ.

gaps: prints the gaps between consecutive staves of each page of each PDF,
and the pages with a gap below NATURAL pt, the gap between the staves of
a system at natural spacing; such a page is compressed.

A staff is five equally spaced horizontal lines longer than half the
width of the page.
"""

import collections
import io
import pathlib
import sys
import zipfile

import pymupdf


def staves(page):
    ys = collections.Counter()
    for drawing in page.get_drawings():
        for item in drawing["items"]:
            if item[0] == "l":
                p, q = item[1], item[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > 0.5 * page.rect.width:
                    ys[round(p.y, 2)] += 1
            elif item[0] == "re":
                r = item[1]
                if r.height < 1.0 and r.width > 0.5 * page.rect.width:
                    ys[round((r.y0 + r.y1) / 2, 2)] += 1
    lines = sorted(ys)
    result, i = [], 0
    while i + 4 < len(lines):
        five = lines[i:i + 5]
        steps = [b - a for a, b in zip(five, five[1:])]
        if max(steps) - min(steps) < 0.3 and max(steps) < 10:
            result.append((five[0], five[4]))
            i += 5
        else:
            i += 1
    return result


def scores(directory):
    """Scores of a piece as a map from file name to PDF bytes"""
    result = {}
    if not directory.is_dir():
        return result
    for path in sorted(directory.rglob("*")):
        if path.name.endswith(".pdf"):
            result[path.name] = path.read_bytes()
        elif path.name.endswith("-pdfs.zip"):
            paper = "let" if path.name.endswith("-let-pdfs.zip") else "a4"
            with zipfile.ZipFile(path) as archive:
                for info in archive.infolist():
                    if info.filename.endswith(".pdf"):
                        result[f"{paper}/{pathlib.PurePath(info.filename).name}"] = archive.read(info)
    return result


def layout(data):
    doc = pymupdf.open(stream=data, filetype="pdf")
    return [[round(top, 2) for top, _ in staves(page)] for page in doc]


def compare(old_dir, new_dir, listing):
    status = 0
    for piece in listing.read_text().split():
        old, new = scores(old_dir / piece), scores(new_dir / piece)
        for name in sorted(set(old) | set(new)):
            if name not in old or name not in new:
                print(f"{piece}: {name}: only {'now' if name in new else 'before'}")
                status = 1
                continue
            a, b = layout(old[name]), layout(new[name])
            if a == b:
                print(f"{piece}: {name}: same staff positions on {len(a)} pages")
            else:
                status = 1
                pages = [n for n in range(1, max(len(a), len(b)) + 1)
                         if n > len(a) or n > len(b) or a[n - 1] != b[n - 1]]
                print(f"{piece}: {name}: {len(a)} pages before, {len(b)} now; pages that differ: {pages}")
    return status


def gaps(natural, paths):
    for path in paths:
        doc = pymupdf.open(path)
        compressed = []
        print(f"== {path}: {doc.page_count} pages")
        for n, page in enumerate(doc, 1):
            st = staves(page)
            g = [b[0] - a[1] for a, b in zip(st, st[1:])]
            print(f"page {n}: {len(st)} staves, gaps {[round(x, 1) for x in g]}")
            if g and min(g) < natural - 0.05:
                compressed.append(f"{n} (smallest gap {min(g):.1f}, {sum(x < natural - 0.05 for x in g)} of {len(g)} gaps)")
        print(f"compressed: {len(compressed)} pages: {', '.join(compressed) or 'none'}")
    return 0


if sys.argv[1] == "compare":
    sys.exit(compare(*map(pathlib.Path, sys.argv[2:5])))
else:
    sys.exit(gaps(float(sys.argv[2]), sys.argv[3:]))
