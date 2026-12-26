# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: extra10.py PIECEDIR OUTDIR
#
# Writes OUTDIR/overrun.tsv, the objects of each system whose ink ends more
# than 0.25 pt right of the right end of its staff lines, and
# OUTDIR/clefdigit.tsv, the contacts of a clef with a digit, such as the 8
# of a transposing clef, which measure.py leaves out, and, from round 18
# on, OUTDIR/skipped.tsv, the contacts of two note heads and of a bar line
# with a hairpin or dashed line, which measure.py also leaves out, with the
# horizontal distance of the centres of the two objects, and, from round
# 20 on, for two note heads, the standard placement that geom.head_pair
# finds (unison, third, or second), or "counted"
import os
import sys
import shapely
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geom
import measure


def clef_digit(a, b):
    ca, cb = a["cls"], b["cls"]
    if {ca, cb} == {"clef", "text"}:
        t = a if ca == "text" else b
        return t["name"] in geom.DIGITS
    return False


SKIP = ({"head"}, {"bar", "diag"}, {"bar", "dashed"})


def skipped(a, b):
    return {a["cls"], b["cls"]} in SKIP


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    natural = geom.natural
    fo = open(os.path.join(out, "overrun.tsv"), "w")
    fc = open(os.path.join(out, "clefdigit.tsv"), "w")
    fs = open(os.path.join(out, "skipped.tsv"), "w")
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tdx\tbboxA\tbboxB\tsrcA\tsrcB\tkind", file=fs)
    print("key\tpage\tsystem\tstaff_x1\tcls\tname\tbbox\tsrc", file=fo)
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tbboxA\tbboxB\tsrcA\tsrcB", file=fc)
    for key, data in measure.members(piecedir):
        if measure.kind_of(key) != "pdf":
            continue
        doc = pymupdf.open(stream=data, filetype="pdf")
        fonts = geom.FontCache(doc)
        for page in doc:
            if measure.turned(page):
                continue
            pno = page.number + 1
            objs, staves, ss, erasers = geom.page_objects(doc, page, fonts.page_fonts(page.number))
            links = measure.page_links(page)
            fb = lambda g: ",".join(f"{v:.2f}" for v in g.bounds)
            for si, sy in enumerate(geom.systems(staves, objs)):
                top, bot = sy[0]["top"], sy[-1]["bottom"]
                x1 = max(s["x1"] for s in sy)
                for o in objs:
                    b = o["geom"].bounds
                    if top - 0.5 <= (b[1] + b[3]) / 2 <= bot + 0.5 and b[2] > x1 + 0.25:
                        print(key, pno, si, f"{x1:.2f}", o["cls"], o["name"], fb(o["geom"]),
                              measure.source(b, links), sep="\t", file=fo)
            # Contacts with the clef digit exemption of geom.natural lifted
            geom.natural = lambda a, b, *r, **k: False if clef_digit(a, b) else natural(a, b, *r, **k)
            try:
                for c in geom.contacts(objs, measure.TOL, staves):
                    a, b = c["a"], c["b"]
                    if clef_digit(a, b):
                        print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.4f}",
                              f"{c['dist']:.4f}", fb(a["geom"]), fb(b["geom"]),
                              measure.source(a["geom"].bounds, links), measure.source(b["geom"].bounds, links),
                              sep="\t", file=fc)
            finally:
                geom.natural = natural
            # Contacts that the skipped classes of geom.natural leave out
            geom.natural = lambda a, b, *r, **k: False if skipped(a, b) else natural(a, b, *r, **k)
            try:
                for c in geom.contacts(objs, measure.TOL, staves):
                    a, b = c["a"], c["b"]
                    if skipped(a, b):
                        ba, bb = a["geom"].bounds, b["geom"].bounds
                        dx = abs((ba[0] + ba[2]) / 2 - (bb[0] + bb[2]) / 2)
                        print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.4f}",
                              f"{c['dist']:.4f}", f"{dx:.2f}", fb(a["geom"]), fb(b["geom"]),
                              measure.source(ba, links), measure.source(bb, links),
                              (geom.head_pair(a, b, staves) or "counted") if a["cls"] == b["cls"] == "head" else "",
                              sep="\t", file=fs)
            finally:
                geom.natural = natural
        doc.close()
    fo.close()
    fc.close()
    fs.close()


if __name__ == "__main__":
    main()
