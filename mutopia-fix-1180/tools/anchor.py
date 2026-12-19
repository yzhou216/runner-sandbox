# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# anchor.py NEW PAGE BBOX PUB [WORD]: nearest text word to BBOX on NEW's
# page, and each occurrence of it in PUB with the offset box
import sys, pymupdf
new, page, bb, pub = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]
x0, y0, x1, y1 = map(float, bb.split(","))
cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
ws = [w for w in pymupdf.open(new)[page - 1].get_text("words") if len(w[4]) >= 3 and not w[4].isdigit()]
if len(sys.argv) > 5:
    ws = [w for w in ws if w[4] == sys.argv[5]]
w = min(ws, key=lambda w: ((w[0] + w[2]) / 2 - cx) ** 2 + ((w[1] + w[3]) / 2 - cy) ** 2)
dx, dy = x0 - w[0], y0 - w[1]
print("anchor", w[4], [round(v) for v in w[:4]], "offset", round(dx), round(dy))
d = pymupdf.open(pub)
for i, p in enumerate(d):
    for v in p.get_text("words"):
        if v[4] == w[4]:
            print(i + 1, "%d,%d,%d,%d" % (v[0] + dx, v[1] + dy, v[0] + dx + x1 - x0, v[1] + dy + y1 - y0))
