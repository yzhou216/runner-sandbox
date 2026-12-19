# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# sheet.py OUT.png ZOOM SPEC...: SPEC is LABEL|PDF|PAGE|x0,y0,x1,y1 (crop
# 30 pt wider on each side and 22 pt taller above and below, box outlined in
# red); stacks labelled crops into one image
import sys, pymupdf
from PIL import Image, ImageDraw
out, zoom = sys.argv[1], float(sys.argv[2])
ims = []
for spec in sys.argv[3:]:
    label, pdf, page, bb = spec.split("|")
    x0, y0, x1, y1 = map(float, bb.split(","))
    d = pymupdf.open(pdf); p = d[int(page) - 1]
    r = pymupdf.Rect(x0 - 30, y0 - 22, x1 + 30, y1 + 22) & p.rect
    pix = p.get_pixmap(matrix=pymupdf.Matrix(zoom, zoom), clip=r)
    im = Image.frombytes("RGB", (pix.width, pix.height), pix.samples)
    dr = ImageDraw.Draw(im)
    bx = ((x0 - r.x0) * zoom - 2, (y0 - r.y0) * zoom - 2, (x1 - r.x0) * zoom + 2, (y1 - r.y0) * zoom + 2)
    dr.rectangle(bx, outline=(255, 0, 0))
    lab = Image.new("RGB", (max(im.width, 300), 16), (230, 230, 255)); ImageDraw.Draw(lab).text((2, 2), label, fill=(0, 0, 0))
    ims.append(lab); ims.append(im)
W = max(i.width for i in ims); H = sum(i.height for i in ims) + 2 * len(ims)
c = Image.new("RGB", (W, H), (255, 255, 255)); y = 0
for i in ims: c.paste(i, (0, y)); y += i.height + 2
c.save(out); print(out, W, H)
