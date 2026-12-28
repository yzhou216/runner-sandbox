# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: measure.py PIECEDIR OUTDIR [LYDIR]
#
# Measures the published files of one engraved piece (the dist/ftp
# directory of the piece): for each PDF, unpacked from the zip files where
# needed, the pages, a hash of each rendered page, the ink contacts between
# objects that should not touch (geom.py), the gaps between the staves and
# systems of each page in staff spaces, and the ink outside the page; for
# each MIDI file, its notes; and the SHA-256 of every file and zip member.
# Each contact also names the source of each of its two objects, from the
# point-and-click link whose rectangle covers most of the object, and,
# with LYDIR, the copy of the piece that LilyPond read, the line before
# and the line of each source.  Each contact also names the source of the
# note head nearest to it (headsrc), by which contacts are matched between
# two engravings, and a curve is a tie, slur, or phrasing slur after the
# text at its source.  A slur, phrasing slur, or grace-note slur that ends
# at a stem and touches it within SLUR_STEM_TIP staff spaces of its tip is
# left out of contacts.tsv and listed in slurstem.tsv, with every other
# curve on a stem, which counts.
import sys
import os
import io
import csv
import zipfile
import hashlib
import collections
import re
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import mido
import shapely
import geom

TOL = 0.05


def members(piecedir):
    """Yield (key, bytes) of each file, with zip members as ZIP/MEMBER."""
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if not os.path.isfile(p):
            continue
        data = open(p, "rb").read()
        yield f, data
        if f.endswith(".zip"):
            with zipfile.ZipFile(io.BytesIO(data)) as z:
                for m in sorted(z.namelist()):
                    yield f"{f}/{m}", z.read(m)


def kind_of(key):
    return "pdf" if key.endswith(".pdf") else "mid" if key.endswith(".mid") else None


def midi_notes(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    rows = []
    for ti, tr in enumerate(mf.tracks):
        t = 0
        on = collections.defaultdict(list)
        for msg in tr:
            t += msg.time
            if msg.type == "note_on" and msg.velocity > 0:
                on[(msg.channel, msg.note)].append((t, msg.velocity))
            elif msg.type in ("note_off", "note_on"):
                q = on.get((msg.channel, msg.note))
                if q:
                    s, v = q.pop(0)
                    rows.append((ti, msg.channel, msg.note, s, t, v))
        for (ch, n), q in on.items():
            for s, v in q:
                rows.append((ti, ch, n, s, -1, v))
    return mf.ticks_per_beat, sorted(rows)


LINK = re.compile(r"^textedit://(.*):(\d+):(\d+):(\d+)$")


def page_links(page):
    """Point-and-click links of the page as (rect, file:line:col)."""
    out = []
    for l in page.get_links():
        m = LINK.match(l.get("uri") or "")
        if not m:
            continue
        path = m.group(1)
        # The copy that LilyPond read lies in a scratch directory; keep the
        # path below the directory of the piece
        path = re.sub(r"^.*?/tmp\.[^/]+/(?:ly|src)/[^/]+/", "", path)
        out.append((tuple(l["from"]), f"{path}:{m.group(2)}:{m.group(3)}"))
    return out


def source(b, links):
    """Link that covers most of the box b, the smaller one on a tie."""
    best = None
    area = max((b[2] - b[0]) * (b[3] - b[1]), 1e-6)
    for r, s in links:
        w = min(b[2], r[2]) - max(b[0], r[0])
        h = min(b[3], r[3]) - max(b[1], r[1])
        if w < 0 or h < 0:
            continue
        key = (round(w * h / area, 3), -(r[2] - r[0]) * (r[3] - r[1]))
        if best is None or key > best[0]:
            best = (key, s)
    return best[1] if best else "-"


def curve_kind(src):
    """Tie, slur, or phrasing slur, from the text at the source of a curve."""
    if LYDIR is None or src == "-":
        return "curve"
    path, line, col = src.rsplit(":", 2)[0], int(src.rsplit(":", 2)[1]), int(src.rsplit(":", 2)[2])
    text(src)
    ls = LINES.get(path) or []
    if not 0 < line <= len(ls):
        return "curve"
    t = ls[line - 1][col:col + 2]
    if t.startswith("~"):
        return "tie"
    if t.startswith("\\("):
        return "phslur"
    if t.startswith("("):
        return "slur"
    return "curve"


def slur_kind(src):
    """Kind of a curve from its source, with a direction prefix such as ^(
    or _( read through, and the automatic slur of a grace note"""
    if src != "-" and re.search(r"(^|/)grace-init\.ly:", src):
        return "grace"
    k = curve_kind(src)
    if k != "curve" or LYDIR is None or src == "-":
        return k
    path, line, col = src.rsplit(":", 2)[0], int(src.rsplit(":", 2)[1]), int(src.rsplit(":", 2)[2])
    ls = LINES.get(path) or []
    if not 0 < line <= len(ls):
        return k
    t = ls[line - 1][col:col + 3]
    if t[:1] in "^_-" and t[1:2] == "(":
        return "slur"
    if t[:1] in "^_-" and t[1:3] == "\\(":
        return "phslur"
    return k


SLUR_STEM_TIP = 1.0


def turned(page):
    """True when the page has more long vertical lines than horizontal."""
    h = v = 0
    for d in page.get_drawings():
        for it in d["items"]:
            if it[0] == "l":
                p, q = it[1], it[2]
                h += abs(p.y - q.y) < 0.02 and abs(q.x - p.x) > 40
                v += abs(p.x - q.x) < 0.02 and abs(q.y - p.y) > 40
    return v >= 5 and v > 2 * h


LYDIR = None
LINES = {}


def text(src):
    """The line before and the line of SRC in LYDIR, tabs made spaces."""
    if LYDIR is None or src == "-":
        return "-"
    path, line = src.rsplit(":", 2)[0], int(src.rsplit(":", 2)[1])
    if path not in LINES:
        try:
            LINES[path] = open(os.path.join(LYDIR, path), encoding="utf-8", errors="replace").read().split("\n")
        except OSError:
            LINES[path] = []
    ls = LINES[path]
    t = " // ".join(ls[i].strip() for i in (line - 2, line - 1) if 0 <= i < len(ls))
    return re.sub(r"\s+", " ", t)[:300] or "-"


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    global LYDIR
    LYDIR = sys.argv[3] if len(sys.argv) > 3 else None
    os.makedirs(out, exist_ok=True)
    fcsv = open(os.path.join(out, "files.tsv"), "w")
    pcsv = open(os.path.join(out, "pages.tsv"), "w")
    ccsv = open(os.path.join(out, "contacts.tsv"), "w")
    gcsv = open(os.path.join(out, "gaps.tsv"), "w")
    mcsv = open(os.path.join(out, "midi.tsv"), "w")
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tx0\ty0\tx1\ty1\tbboxA\tbboxB\tsrcA\tsrcB\ttextA\ttextB\theadsrc", file=ccsv)
    print("key\tpage\twidth\theight\trender_md5\tobjects\tstaves\tsystems\tink_x0\tink_y0\tink_x1\tink_y1\toutside", file=pcsv)
    scsv = open(os.path.join(out, "systems.tsv"), "w")
    print("key\tpage\tsystem\tstaves\tx0\tx1\ttop\tbottom\tss\tink_x1", file=scsv)
    # Slurs that end at a stem and touch it near its tip, which LilyPond
    # attaches there, and so are left out of contacts.tsv (01:40Z)
    tcsv = open(os.path.join(out, "slurstem.tsv"), "w")
    print("key\tpage\tkind\tend\ttip_ss\tbboxCurve\tbboxStem\tsrcCurve\tsrcStem\tcounted", file=tcsv)
    print("key\tpage\tsystem\tkind\tindex\tgap_ss\tss\ty_upper\ty_lower\tobjects_between", file=gcsv)
    print("key\ttpq\ttrack\tchannel\tnote\ton\toff\tvelocity", file=mcsv)
    for key, data in members(piecedir):
        print(f"{key}\t{len(data)}\t{hashlib.sha256(data).hexdigest()}", file=fcsv)
        k = kind_of(key)
        if k == "mid":
            try:
                tpq, rows = midi_notes(data)
                for r in rows:
                    print(key, tpq, *r, sep="\t", file=mcsv)
            except Exception as e:
                print(key, "ERROR", repr(e), sep="\t", file=mcsv)
        elif k == "pdf":
            doc = pymupdf.open(stream=data, filetype="pdf")
            fonts = geom.FontCache(doc)
            for page0 in doc:
                pno = page0.number + 1
                # A page whose music LilyPond printed turned by 90 degrees,
                # as for set-default-paper-size with 'landscape, is measured
                # on a copy turned back, without its links
                if turned(page0):
                    tdoc = pymupdf.open()
                    page = tdoc.new_page(width=page0.rect.height, height=page0.rect.width)
                    page.show_pdf_page(page.rect, doc, page0.number, rotate=90)
                    objs, staves, ss, erasers = geom.page_objects(tdoc, page, geom.FontCache(tdoc).page_fonts(0))
                else:
                    page = page0
                    objs, staves, ss, erasers = geom.page_objects(doc, page, fonts.page_fonts(page.number))
                pix = page.get_pixmap(matrix=pymupdf.Matrix(1, 1), colorspace=pymupdf.csGRAY, alpha=False)
                md5 = hashlib.md5(pix.samples).hexdigest()
                if objs:
                    bx = [o["geom"].bounds for o in objs]
                    ink = (min(b[0] for b in bx), min(b[1] for b in bx), max(b[2] for b in bx), max(b[3] for b in bx))
                else:
                    ink = (0, 0, 0, 0)
                W, H = page.rect.width, page.rect.height
                outside = int(ink[0] < 0 or ink[1] < 0 or ink[2] > W or ink[3] > H)
                systs = geom.systems(staves, objs)
                print(key, pno, f"{W:.2f}", f"{H:.2f}", md5, len(objs), len(staves), len(systs),
                      *(f"{v:.2f}" for v in ink), outside, sep="\t", file=pcsv)
                # Horizontal extent of each system, from its staff lines,
                # and the right edge of the ink between its top and bottom
                # lines, for systems that run past the line width
                for si, sy in enumerate(systs):
                    top, bot = sy[0]["top"], sy[-1]["bottom"]
                    inside = [o["geom"].bounds[2] for o in objs
                              if top - 0.5 <= (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 <= bot + 0.5]
                    print(key, pno, si, len(sy), f"{min(s['x0'] for s in sy):.2f}", f"{max(s['x1'] for s in sy):.2f}",
                          f"{top:.2f}", f"{bot:.2f}", f"{sy[0]['ss']:.3f}", f"{max(inside) if inside else 0:.2f}",
                          sep="\t", file=scsv)
                # Gaps
                prev_last = None
                for si, sy in enumerate(systs):
                    if prev_last is not None:
                        a, b = prev_last, sy[0]
                        nb = sum(1 for o in objs if a["bottom"] + 0.3 < (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 < b["top"] - 0.3
                                 and o["cls"] in ("text", "dyn", "hline"))
                        print(key, pno, si, "system", 0, f"{(b['top'] - a['bottom']) / a['ss']:.4f}", f"{a['ss']:.4f}",
                              f"{a['bottom']:.3f}", f"{b['top']:.3f}", nb, sep="\t", file=gcsv)
                    for ti in range(1, len(sy)):
                        a, b = sy[ti - 1], sy[ti]
                        nb = sum(1 for o in objs if a["bottom"] + 0.3 < (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 < b["top"] - 0.3
                                 and o["cls"] in ("text", "dyn", "hline"))
                        print(key, pno, si, "staff", ti, f"{(b['top'] - a['bottom']) / a['ss']:.4f}", f"{a['ss']:.4f}",
                              f"{a['bottom']:.3f}", f"{b['top']:.3f}", nb, sep="\t", file=gcsv)
                    prev_last = sy[-1]
                links = page_links(page) if page is page0 else []
                heads = [o for o in objs if o["cls"] == "head"]
                htree = shapely.STRtree([o["geom"] for o in heads]) if heads else None
                for c in geom.contacts(objs, TOL, staves):
                    a, b = c["a"], c["b"]
                    sa, sb = source(a["geom"].bounds, links), source(b["geom"].bounds, links)
                    ca, cb = a["cls"], b["cls"]
                    if {ca, cb} == {"curve", "stem"}:
                        cv, sm = (a, b) if ca == "curve" else (b, a)
                        scv = sa if ca == "curve" else sb
                        sk = slur_kind(scv)
                        end = geom.curve_end(cv, c["center"])
                        tip = geom.stem_tip_distance(sm, c["center"], heads, staves, ss)
                        normal = end and sk in ("slur", "phslur", "grace") and tip <= SLUR_STEM_TIP
                        fb0 = lambda g: ",".join(f"{v:.2f}" for v in g.bounds)
                        print(key, pno, sk, int(end), f"{tip:.3f}", fb0(cv["geom"]), fb0(sm["geom"]), scv,
                              sb if ca == "curve" else sa, int(not normal), sep="\t", file=tcsv)
                        if normal:
                            continue
                    if ca == "curve":
                        ca = curve_kind(sa)
                    if cb == "curve":
                        cb = curve_kind(sb)
                    hs = "-"
                    if htree is not None and links:
                        h = heads[int(htree.nearest(shapely.Point(*c["center"])))]
                        hs = source(h["geom"].bounds, links)
                    fb = lambda g: ",".join(f"{v:.2f}" for v in g.bounds)
                    print(key, pno, ca, a["name"], cb, b["name"], f"{c['area']:.4f}", f"{c['dist']:.4f}",
                          *(f"{v:.2f}" for v in c["reg"]), fb(a["geom"]), fb(b["geom"]),
                          sa, sb, text(sa), text(sb), hs, sep="\t", file=ccsv)
            doc.close()
    for f in (fcsv, pcsv, ccsv, gcsv, mcsv, scsv, tcsv):
        f.close()


if __name__ == "__main__":
    main()
