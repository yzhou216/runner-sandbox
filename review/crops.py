# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Render crops of the PDFs of a build around given points.

Usage: crops.py TAG LIST PDFDIR OUTDIR

Each line of LIST is "TAG PAPER FILE PAGE X Y W H NAME" in points from the
top left of the page; lines of other tags are skipped.  Red ticks on the
edges of each crop point at X and Y.
"""

import os
import sys

import pymupdf

tag, lst, pdfdir, out = sys.argv[1:5]
os.makedirs(out, exist_ok=True)
for line in open(lst):
    f = line.split()
    if len(f) < 9 or f[0] != tag:
        continue
    _, paper, name, page, x, y, w, h, label = f[:9]
    x, y, w, h = float(x), float(y), float(w), float(h)
    doc = pymupdf.open(os.path.join(pdfdir, paper, name + ".pdf"))
    pg = doc[int(page) - 1]
    clip = pymupdf.Rect(x - w / 2, y - h / 2, x + w / 2, y + h / 2)
    red = (1, 0, 0)
    t = min(w, h) / 25
    pg.draw_line((x, clip.y0), (x, clip.y0 + t), color=red, width=t / 6)
    pg.draw_line((x, clip.y1), (x, clip.y1 - t), color=red, width=t / 6)
    pg.draw_line((clip.x0, y), (clip.x0 + t, y), color=red, width=t / 6)
    pg.draw_line((clip.x1, y), (clip.x1 - t, y), color=red, width=t / 6)
    zoom = min(12.0, 900 / max(w, h))
    pix = pg.get_pixmap(matrix=pymupdf.Matrix(zoom, zoom), clip=clip)
    pix.save(os.path.join(out, label + ".png"))
