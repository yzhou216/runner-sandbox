# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Text printed over text in LilyPond PDFs, which the scan of colored grobs
# misses for top-level markup.
#
# Usage: textoverprint.py PDF...
#
# Takes the printable characters of the text fonts of each page, those
# that are not of Emmentaler, with their origins and font sizes, and
# reports two characters of different text lines whose boxes overlap
# horizontally by more than a third of the smaller size and whose baselines
# lie closer than half of it, with both lines.
import sys

import pymupdf


def chars(page):
    out = []
    raw = page.get_text("rawdict")
    for b, block in enumerate(raw["blocks"]):
        for l, line in enumerate(block.get("lines", [])):
            text = "".join(c["c"] for s in line["spans"] for c in s["chars"])
            for span in line["spans"]:
                size = span["size"]
                if "emmentaler" in span["font"].lower():
                    continue
                for c in span["chars"]:
                    if c["c"].isspace() or not c["c"].isprintable():
                        continue
                    x0, _, x1, _ = c["bbox"]
                    out.append(((b, l), c["origin"][1], x0, x1, size, text))
    return out


for path in sys.argv[1:]:
    doc = pymupdf.open(path)
    found = 0
    for n, page in enumerate(doc, 1):
        cs = sorted(chars(page), key=lambda c: c[1])
        seen = set()
        for i, a in enumerate(cs):
            for b in cs[i + 1:]:
                size = min(a[4], b[4])
                if b[1] - a[1] >= 0.5 * size:
                    break
                if a[0] == b[0] or (a[0], b[0]) in seen:
                    continue
                if min(a[3], b[3]) - max(a[2], b[2]) > size / 3:
                    seen.add((a[0], b[0]))
                    found += 1
                    print(f"{path}\tpage {n}\ty {a[1]:.1f} {b[1]:.1f}\t{a[5][:60]!r}\t{b[5][:60]!r}")
    print(f"{path}: {doc.page_count} pages, {found} overprinted line pairs")
