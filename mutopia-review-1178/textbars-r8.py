# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Find text that a bar line or a span bar crosses in LilyPond PDF files.
#
# Usage: textbars-r8.py ROOT
#
# ROOT is the dist/ftp directory of a build.  Each PDF file under ROOT, and
# each one in a -pdfs.zip, is searched.  Bar lines and span bars are the
# vertical lines that the PDF draws as lines and whose two ends lie within
# 0.5 pt of the top or bottom line of a staff, which gaps-r8.py finds.  Text
# is every span of a text font, and the dynamic letters f, m, p, r, s, and
# z of Emmentaler, each character with the tight box of its glyph.  A
# character counts as crossed when the ink of a bar line, its line width
# included, overlaps the box by more than OVERLAP horizontally and by more
# than DEPTH vertically, or by the whole height of a box less than DEPTH
# high.  The output has one line per crossed span: file, page, the span, the
# crossed characters, the number of bar lines that cross it, with the lines
# of a double bar line, less than 4 pt apart, counted as one, and the x and y
# of the first crossing in points.
import io
import runpy
import sys
import zipfile
from pathlib import Path

import pymupdf

gaps = runpy.run_path(str(Path(__file__).with_name("gaps-r8.py")), run_name="gaps")

OVERLAP = 0.2  # pt
DEPTH = 1.0  # pt
DYNAMICS = set("fmprsz")


def bars_of(page):
    hor, ver = gaps["lines_of"](page)
    edges = [y for s in gaps["staves_of"](hor) for y in (s["top"], s["bottom"])]

    def on_staff(y):
        return any(abs(y - e) < 0.5 for e in edges)

    lines = [(item[1].x, min(item[1].y, item[2].y), max(item[1].y, item[2].y), d.get("width") or 0)
             for d in page.get_drawings() for item in d["items"]
             if item[0] == "l" and abs(item[1].x - item[2].x) < 0.01 and abs(item[1].y - item[2].y) > 1]
    return [(x, y0, y1, w) for x, y0, y1, w in lines if on_staff(y0) and on_staff(y1)]


def crossed(page):
    bars = bars_of(page)
    flags = pymupdf.TEXTFLAGS_RAWDICT | pymupdf.TEXT_ACCURATE_BBOXES
    for block in page.get_text("rawdict", flags=flags)["blocks"]:
        for line in block.get("lines", []):
            for span in line["spans"]:
                music = "emmentaler" in span["font"].lower()
                text = "".join(c["c"] for c in span["chars"])
                if music and not (text.strip() and set(text.strip()) <= DYNAMICS):
                    continue
                hits = []
                for c in span["chars"]:
                    if not c["c"].strip():
                        continue
                    x0, y0, x1, y1 = c["bbox"]
                    for x, b0, b1, w in bars:
                        across = min(x1, x + w / 2) - max(x0, x - w / 2)
                        down = min(y1, b1) - max(y0, b0)
                        if across > OVERLAP and down > min(DEPTH, y1 - y0 - 0.01):
                            hits.append((c["c"], x, (y0 + y1) / 2))
                if hits:
                    yield text.strip(), hits


def pdfs(root):
    for path in sorted(Path(root).rglob("*")):
        if path.suffix == ".pdf":
            yield str(path.relative_to(root)), pymupdf.open(path)
        elif path.name.endswith("-pdfs.zip"):
            with zipfile.ZipFile(path) as z:
                for member in sorted(z.namelist()):
                    if member.endswith(".pdf"):
                        yield (f"{path.relative_to(root)}:{member}",
                               pymupdf.open(stream=io.BytesIO(z.read(member)), filetype="pdf"))


def main():
    for name, doc in pdfs(Path(sys.argv[1])):
        for number, page in enumerate(doc, 1):
            for text, hits in crossed(page):
                chars = "".join(dict.fromkeys(c for c, x, y in hits))
                xs = sorted({x for c, x, y in hits})
                count = 1 + sum(b - a > 4 for a, b in zip(xs, xs[1:]))
                print(f"{name}\t{number}\t{text}\t{chars}\t{count}\t{hits[0][1]:.1f}\t{hits[0][2]:.1f}")


if __name__ == "__main__":
    main()
