# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Spans and drawings that differ between two PDFs, page by page, by text,
# font, and position rounded to 0.01 pt
import sys
import pymupdf


def items(page):
    out = []
    for s in page.get_texttrace():
        if s['type'] == 3:
            continue
        o = s['chars'][0][2] if s['chars'] else (0, 0)
        out.append(('span', s['font'], ''.join(chr(c[0]) for c in s['chars']), round(o[0], 2), round(o[1], 2)))
    for p in page.get_drawings():
        r = p['rect']
        out.append(('draw', p['type'], ''.join(i[0] for i in p['items'])[:12], round(r.x0, 2), round(r.y0, 2), round(r.x1, 2), round(r.y1, 2)))
    return out


a, b = pymupdf.open(sys.argv[1]), pymupdf.open(sys.argv[2])
print(f'pages {len(a)} {len(b)}')
for n in range(min(len(a), len(b))):
    A, B = items(a[n]), items(b[n])
    sa, sb = set(A), set(B)
    for x in sorted(sa - sb):
        print(f'  p{n + 1} - {x}')
    for x in sorted(sb - sa):
        print(f'  p{n + 1} + {x}')
