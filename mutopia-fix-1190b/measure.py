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
# and the line of each source.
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


def head_links(links, heads):
    """Center and link of each note head that a link covers."""
    out = []
    for b in heads:
        cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
        for r, src in links:
            if r[0] <= cx <= r[2] and r[1] <= cy <= r[3]:
                out.append((cx, cy, src))
                break
    return out


def nearest(c, hl, links):
    """Link of the note head nearest to the point c, else the nearest link."""
    if hl:
        return min(hl, key=lambda h: (h[0] - c[0]) ** 2 + (h[1] - c[1]) ** 2)[2]
    if links:
        return min(links, key=lambda l: ((l[0][0] + l[0][2]) / 2 - c[0]) ** 2 + ((l[0][1] + l[0][3]) / 2 - c[1]) ** 2)[1]
    return "-"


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
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tx0\ty0\tx1\ty1\tbboxA\tbboxB\tsrcA\tsrcB\ttextA\ttextB\tnear\ttextNear", file=ccsv)
    print("key\tpage\twidth\theight\trender_md5\tobjects\tstaves\tsystems\tink_x0\tink_y0\tink_x1\tink_y1\toutside", file=pcsv)
    scsv = open(os.path.join(out, "systems.tsv"), "w")
    print("key\tpage\tsystem\tstaves\tx0\tx1\ttop\tbottom\tss\tink_x1", file=scsv)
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
                # on a copy turned back, without its links.  A page on which
                # no staff is found upright is tried turned both ways; the
                # turn that finds the most staves, and of those the one that
                # puts the clefs at the left, is measured, so that each
                # system starts at the left and its brace and start bar link
                # its staves.  A page whose staves are found upright is not
                # turned, even when its bar lines outnumber its long staff
                # lines.
                page = page0
                objs, staves, ss, erasers = geom.page_objects(doc, page, fonts.page_fonts(page.number))
                if not staves:
                    best = None
                    for rot in (-90, 90):
                        tdoc = pymupdf.open()
                        tpage = tdoc.new_page(width=page0.rect.height, height=page0.rect.width)
                        tpage.show_pdf_page(tpage.rect, doc, page0.number, rotate=rot)
                        res = geom.page_objects(tdoc, tpage, geom.FontCache(tdoc).page_fonts(0))
                        cx = sorted((o["geom"].bounds[0] + o["geom"].bounds[2]) / 2 for o in res[0] if o["cls"] == "clef")
                        rank = (-len(res[1]), cx[len(cx) // 2] if cx else tpage.rect.width)
                        if res[1] and (best is None or rank < best[0]):
                            best = (rank, tdoc, tpage, res)
                    if best is not None:
                        _, tdoc, page, (objs, staves, ss, erasers) = best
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
                        print(key, pno, si, "system", 0, f"{(b['top'] - a['bottom']) / a['ss']:.3f}", f"{a['ss']:.3f}",
                              f"{a['bottom']:.2f}", f"{b['top']:.2f}", nb, sep="\t", file=gcsv)
                    for ti in range(1, len(sy)):
                        a, b = sy[ti - 1], sy[ti]
                        nb = sum(1 for o in objs if a["bottom"] + 0.3 < (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 < b["top"] - 0.3
                                 and o["cls"] in ("text", "dyn", "hline"))
                        print(key, pno, si, "staff", ti, f"{(b['top'] - a['bottom']) / a['ss']:.3f}", f"{a['ss']:.3f}",
                              f"{a['bottom']:.2f}", f"{b['top']:.2f}", nb, sep="\t", file=gcsv)
                    prev_last = sy[-1]
                if page is page0:
                    links = page_links(page)
                else:
                    # Links of a turned page, mapped onto the copy turned
                    # back by whichever quarter turn puts more note heads
                    # inside them
                    W0, H0 = page0.rect.width, page0.rect.height
                    raw = page_links(page0)
                    hb = [o["geom"].bounds for o in objs if o["cls"] == "head"]
                    cands = []
                    for f in (lambda x, y: (y, W0 - x), lambda x, y: (H0 - y, x)):
                        m = []
                        for r, src in raw:
                            a, b = f(r[0], r[1]), f(r[2], r[3])
                            m.append(((min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1])), src))
                        cands.append((len(head_links(m, hb)), m))
                    links = max(cands, key=lambda t: t[0])[1]
                hl = head_links(links, [o["geom"].bounds for o in objs if o["cls"] == "head"])
                for c in geom.contacts(objs, TOL, staves):
                    a, b = c["a"], c["b"]
                    sa, sb = source(a["geom"].bounds, links), source(b["geom"].bounds, links)
                    nr = nearest(c["center"], hl, links)
                    fb = lambda g: ",".join(f"{v:.2f}" for v in g.bounds)
                    print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.4f}", f"{c['dist']:.4f}",
                          *(f"{v:.2f}" for v in c["reg"]), fb(a["geom"]), fb(b["geom"]),
                          sa, sb, text(sa), text(sb), nr, text(nr), sep="\t", file=ccsv)
            doc.close()
    for f in (fcsv, pcsv, ccsv, gcsv, mcsv, scsv):
        f.close()


if __name__ == "__main__":
    main()
