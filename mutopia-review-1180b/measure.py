# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: measure.py PIECEDIR OUTDIR
#
# Taken from mutopia/2026-12-24-review-1181c.  Each contact also gets the
# source location of the nearest note head (nh), from the point-and-click
# link of that note head, and the distance to it (nhd), for matching
# contacts across layouts.
#
# Measures the published files of one engraved piece (the dist/ftp
# directory of the piece): for each PDF, unpacked from the zip files where
# needed, the pages, a hash of each rendered page, the ink contacts between
# objects that should not touch (geom.py), those that a white object
# hides (hidden.tsv), the gaps between the staves and
# systems of each page in staff spaces, and the ink outside the page; for
# each MIDI file, its notes; and the SHA-256 of every file and zip member.
# staves.tsv gives each staff with its right end and the right end of the
# ink within two staff spaces of it, for over-full systems.
import sys
import os
import io
import csv
import zipfile
import hashlib
import collections
import re
import urllib.parse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import mido
import geom

TOL = 0.05
URI = re.compile(r"^textedit://(.*):(\d+):(\d+):(\d+)$")


def rel(path):
    m = re.search(r"/ly/[^/]+/(.*)$", path)
    return m.group(1) if m else os.path.basename(path)


def head_locs(page, objs):
    """Centre and source location of each note head that has a link."""
    links = []
    for ln in page.get_links():
        uri = urllib.parse.unquote(ln.get("uri") or ln.get("file") or "")
        m = URI.match(uri)
        if m:
            r = ln["from"]
            links.append((r.x0, r.y0, r.x1, r.y1, f"{rel(m.group(1))}:{m.group(2)}:{m.group(3)}"))
    out = []
    for o in objs:
        if o["cls"] != "head":
            continue
        b = o["geom"].bounds
        cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
        best = None
        for x0, y0, x1, y1, loc in links:
            if x0 - 0.2 <= cx <= x1 + 0.2 and y0 - 0.2 <= cy <= y1 + 0.2:
                a = (x1 - x0) * (y1 - y0)
                if best is None or a < best[0]:
                    best = (a, loc)
        if best:
            out.append((cx, cy, best[1]))
    return out


def nearest(hl, c):
    best = None
    for cx, cy, loc in hl:
        d = ((cx - c[0]) ** 2 + (cy - c[1]) ** 2) ** 0.5
        if best is None or d < best[0]:
            best = (d, loc)
    return (best[1], f"{best[0]:.1f}") if best else ("", "")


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


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    fcsv = open(os.path.join(out, "files.tsv"), "w")
    pcsv = open(os.path.join(out, "pages.tsv"), "w")
    ccsv = open(os.path.join(out, "contacts.tsv"), "w")
    gcsv = open(os.path.join(out, "gaps.tsv"), "w")
    hcsv = open(os.path.join(out, "hidden.tsv"), "w")
    mcsv = open(os.path.join(out, "midi.tsv"), "w")
    scsv = open(os.path.join(out, "staves.tsv"), "w")
    print("key\tpage\tsystem\tstaff\ttop\tbottom\tss\tx0\tx1\tink_x1", file=scsv)
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tx0\ty0\tx1\ty1\tbboxA\tbboxB\tnh\tnhd", file=ccsv)
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tx0\ty0\tx1\ty1\tbboxA\tbboxB\tnh\tnhd", file=hcsv)
    print("key\tpage\twidth\theight\trender_md5\tobjects\tstaves\tsystems\tink_x0\tink_y0\tink_x1\tink_y1\toutside", file=pcsv)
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
            for page in doc:
                pno = page.number + 1
                objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, fonts.page_fonts(page.number))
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
                # Each staff with the right end of the ink in its band
                for si, sy in enumerate(systs):
                    for ti, st in enumerate(sy):
                        band = [o["geom"].bounds[2] for o in objs
                                if st["top"] - 2 * st["ss"] <= (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 <= st["bottom"] + 2 * st["ss"]]
                        print(key, pno, si, ti, f"{st['top']:.2f}", f"{st['bottom']:.2f}", f"{st['ss']:.3f}",
                              f"{st['x0']:.2f}", f"{st['x1']:.2f}", f"{max(band) if band else 0:.2f}", sep="\t", file=scsv)
                print(key, pno, f"{W:.2f}", f"{H:.2f}", md5, len(objs), len(staves), len(systs),
                      *(f"{v:.2f}" for v in ink), outside, sep="\t", file=pcsv)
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
                fb = lambda g: ",".join(f"{v:.2f}" for v in g.bounds)
                hl = head_locs(page, objs)
                seen = []
                for c in geom.contacts(objs, TOL, staves):
                    a, b = c["a"], c["b"]
                    seen.append((a["cls"], b["cls"], c["center"]))
                    print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.4f}", f"{c['dist']:.4f}",
                          *(f"{v:.2f}" for v in c["reg"]), fb(a["geom"]), fb(b["geom"]), *nearest(hl, c["center"]),
                          sep="\t", file=ccsv)
                # Contacts that only the objects as drawn have, where a
                # white object, such as a whiteout box, covers one of them
                if erasers:
                    for c in geom.contacts(unerased, TOL, staves):
                        a, b = c["a"], c["b"]
                        if any(sa == a["cls"] and sb == b["cls"] and abs(sc[0] - c["center"][0]) < 0.6
                               and abs(sc[1] - c["center"][1]) < 0.6 for sa, sb, sc in seen):
                            continue
                        print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.4f}", f"{c['dist']:.4f}",
                              *(f"{v:.2f}" for v in c["reg"]), fb(a["geom"]), fb(b["geom"]), *nearest(hl, c["center"]),
                              sep="\t", file=hcsv)
            doc.close()
    for f in (fcsv, pcsv, ccsv, gcsv, mcsv, hcsv, scsv):
        f.close()


if __name__ == "__main__":
    main()
