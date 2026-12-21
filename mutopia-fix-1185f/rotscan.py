# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Collision scan and staff gaps of landscape PDFs whose music is drawn
# sideways on portrait pages: each page is first drawn rotated onto a
# landscape page, and the textedit links are mapped the same way.
import importlib.util, io, os, re, sys
import pymupdf

coll_path, gaps_path, out = sys.argv[1], sys.argv[2], sys.argv[3]
spec = importlib.util.spec_from_file_location("collide", coll_path)
collide = importlib.util.module_from_spec(spec); spec.loader.exec_module(collide)
gsrc = open(gaps_path).read().split("status = 0")[0]; gns = {}; exec(gsrc, gns)

def short(uri):
    m = re.match(r"textedit://(.*):(\d+):(\d+):(\d+)$", uri)
    if not m: return uri
    return f"{os.path.basename(m.group(1))}:{m.group(2)}:{m.group(3)}"

with open(out, "w") as log, open(out + ".gaps", "w") as glog:
    for path in sys.argv[4:]:
        src = pymupdf.open(path); rot = pymupdf.open()
        for i, p in enumerate(src):
            w, h = p.rect.width, p.rect.height
            np_ = rot.new_page(width=h, height=w)
            np_.show_pdf_page(np_.rect, src, i, rotate=-90)
        # check the mapping with the first glyph of page 1
        a = src[0].get_texttrace()[0]["chars"][0][2]; b = rot[0].get_texttrace()[0]["chars"][0][2]
        H = src[0].rect.height
        assert abs(b[0] - (H - a[1])) < 0.5 and abs(b[1] - a[0]) < 0.5, (a, b, H)
        rot = pymupdf.open("pdf", rot.tobytes())
        buf = io.StringIO()
        label = os.path.relpath(path)
        collide.check(label, rot, None, {}, buf)
        links = {}
        for row in buf.getvalue().splitlines():
            cols = row.split("\t"); pno = int(cols[1][1:])
            if pno not in links:
                pg = src[pno - 1]; Hs = pg.rect.height; L = []
                for l in pg.get_links():
                    u = l.get("uri", "")
                    if not u.startswith("textedit:"): continue
                    r = pymupdf.Rect(l["from"])
                    L.append((pymupdf.Rect(Hs - r.y1, r.x0, Hs - r.y0, r.x1), short(u)))
                links[pno] = L
            x0, y0, x1, y1 = map(float, cols[4].split(","))
            rr = pymupdf.Rect(x0 - 0.5, y0 - 0.5, x1 + 0.5, y1 + 0.5)
            hits = sorted({u for lr, u in links[pno] if lr.intersects(rr)})
            print(row + "\t" + " ".join(hits[:8]), file=log)
        pages = []
        for n, page in enumerate(rot, 1):
            st = gns["staves"](page); gaps = []
            for i, (top, bottom, ss, x0, x1) in enumerate(st):
                below = [s for s in st[i + 1:] if s[3] < x1 and s[4] > x0]
                if not below: continue
                nx = below[0]
                if abs(nx[2] - ss) > 0.05: continue
                gaps.append((nx[0] - bottom) / ss)
            print(f"{label} page {n}: {len(st)} staves, gaps {[round(g, 2) for g in gaps]}", file=glog)
            if gaps and min(gaps) < 4.99:
                pages.append(f"{n} ({min(gaps):.2f} ss, {sum(g < 4.99 for g in gaps)} of {len(gaps)} gaps)")
        print(f"{label}: {src.page_count} pages, compressed: {', '.join(pages) or 'none'}", file=glog)
        log.flush(); glog.flush()
