# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Crops of the contacts of a contacts.jsonl file as PNG images, with the
contact marked by a red box: crops.py CONTACTS.jsonl OUTDIR [LIMIT]"""
import json
import os
import sys

import pymupdf

src, outdir = sys.argv[1], sys.argv[2]
limit = int(sys.argv[3]) if len(sys.argv) > 3 else 400
os.makedirs(outdir, exist_ok=True)
docs = {}
n = 0
index = open(os.path.join(outdir, 'index.txt'), 'w')
for line in open(src):
    c = json.loads(line)
    if n >= limit:
        break
    doc = docs.setdefault(c['pdf'], pymupdf.open(c['pdf']))
    page = doc[c['page'] - 1]
    x0, y0, x1, y1 = c['at']
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    clip = pymupdf.Rect(cx - 40, cy - 25, cx + 40, cy + 25) & page.rect
    shape = page.new_shape()
    shape.draw_rect(pymupdf.Rect(x0 - 0.6, y0 - 0.6, x1 + 0.6, y1 + 0.6))
    shape.finish(color=(1, 0, 0), width=0.2)
    shape.commit()
    pix = page.get_pixmap(clip=clip, matrix=pymupdf.Matrix(6, 6))
    name = f'{n:04d}.png'
    pix.save(os.path.join(outdir, name))
    index.write(f"{name} {c['pdf']} p{c['page']} {c['a']['k']}:{c['a']['n']}:{c['a']['text']} / {c['b']['k']}:{c['b']['n']}:{c['b']['text']} at {c['at']}\n")
    n += 1
    # reload page without the drawn box for later crops
    docs[c['pdf']] = pymupdf.open(c['pdf'])
