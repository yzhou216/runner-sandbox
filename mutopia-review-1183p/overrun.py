# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: overrun.py PIECEDIR OUT.tsv GAPS.tsv
#
# For each system of each PDF page: the right edge of the ink of its own
# staff lines (the staff-line objects of geom.py, with their stroke and
# caps), the right edge of all ink assigned to the system (each object by
# the vertical centre of its box, to the nearest system), the overrun,
# the object that reaches furthest right, and the right end of the staff
# line paths.  Also the ink left of 0 or right of the paper.  GAPS.tsv
# gets the gaps between consecutive staves and systems in staff spaces
# from line centre to line centre, and from ink edge to ink edge, with six
# decimals.
import io
import os
import sys
import zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geom


def pdfs(piecedir):
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if f.endswith(".pdf"):
            yield f, open(p, "rb").read()
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in sorted(z.namelist()):
                    if m.endswith(".pdf"):
                        yield f"{f}/{m}", z.read(m)


def main():
    piecedir, out, gout = sys.argv[1:4]
    fo, go = open(out, "w"), open(gout, "w")
    print("key\tpage\tsystem\tstaff_ink_x1\tpath_x1\tink_x1\toverrun\tcls\tname\tobj_box\tpage_w\tink_x0_page\tink_x1_page", file=fo)
    print("key\tpage\tkind\tsystem\tindex\tss_upper\tss_lower\tcentre_gap_ss\tedge_gap_ss\tline_w", file=go)
    for key, data in pdfs(piecedir):
        doc = pymupdf.open(stream=data, filetype="pdf")
        fonts = geom.FontCache(doc)
        for page in doc:
            objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, fonts.page_fonts(page.number))
            systs = geom.systems(staves, objs)
            W = page.rect.width
            allx0 = min((o["geom"].bounds[0] for o in unerased), default=0)
            allx1 = max((o["geom"].bounds[2] for o in unerased), default=0)
            if not systs:
                continue
            staffobjs = [o for o in objs if o["cls"] == "staff"]
            # Staff line thickness from the staff objects
            spans = []
            for sy in systs:
                top, bot = sy[0]["top"], sy[-1]["bottom"]
                lines = [o for o in staffobjs if top - 1 <= (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 <= bot + 1]
                spans.append((top, bot, lines))
            assign = [[] for _ in systs]
            for o in unerased:
                if o["cls"] == "staff":
                    continue
                cy = (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2
                i = min(range(len(spans)), key=lambda i: 0 if spans[i][0] <= cy <= spans[i][1]
                        else min(abs(cy - spans[i][0]), abs(cy - spans[i][1])))
                assign[i].append(o)
            for i, (top, bot, lines) in enumerate(spans):
                if not lines:
                    continue
                sx1 = max(o["geom"].bounds[2] for o in lines)
                px1 = max(s["x1"] for s in systs[i])
                if assign[i]:
                    far = max(assign[i], key=lambda o: o["geom"].bounds[2])
                    ix1 = far["geom"].bounds[2]
                else:
                    far, ix1 = None, sx1
                print(key, page.number + 1, i, f"{sx1:.4f}", f"{px1:.4f}", f"{ix1:.4f}", f"{ix1 - sx1:.4f}",
                      far["cls"] if far else "", far["name"] if far else "",
                      ",".join(f"{v:.2f}" for v in far["geom"].bounds) if far else "",
                      f"{W:.2f}", f"{allx0:.4f}", f"{allx1:.4f}", sep="\t", file=fo)
            # Gaps
            def lw(st):
                ls = [o for o in staffobjs if abs((o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 - st["top"]) < 0.3
                      or abs((o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 - st["bottom"]) < 0.3]
                ls = [o for o in ls if abs(o["geom"].bounds[0] - st["x0"]) < 3]
                return min((o["geom"].bounds[3] - o["geom"].bounds[1] for o in ls), default=0.0)
            def exact(st):
                # Unrounded centres of the top and bottom lines of a staff
                ys = []
                for y in (st["top"], st["bottom"]):
                    c = [(o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 for o in staffobjs
                         if abs((o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 - y) < 0.05
                         and o["geom"].bounds[0] <= st["x0"] + 3 and o["geom"].bounds[2] >= st["x1"] - 3]
                    ys.append(c[0] if c else y)
                return ys[0], ys[1], (ys[1] - ys[0]) / 4
            prev = None
            for si, sy in enumerate(systs):
                pairs = []
                if prev is not None:
                    pairs.append(("system", si, 0, prev, sy[0]))
                pairs += [("staff", si, ti, sy[ti - 1], sy[ti]) for ti in range(1, len(sy))]
                for kind, a_i, b_i, a, b in pairs:
                    w = lw(a)
                    at, ab, ass = exact(a)
                    bt, bb, bss = exact(b)
                    c = (bt - ab) / ass
                    e = (bt - ab - w) / ass
                    print(key, page.number + 1, kind, a_i, b_i, f"{ass:.6f}", f"{bss:.6f}", f"{c:.6f}", f"{e:.6f}",
                          f"{w:.4f}", sep="\t", file=go)
                prev = sy[-1]
        doc.close()
    fo.close()
    go.close()


if __name__ == "__main__":
    main()
