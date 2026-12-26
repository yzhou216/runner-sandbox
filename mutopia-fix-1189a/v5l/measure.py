# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: measure.py PIECEDIR OUTDIR
#
# Measures the published files of one engraved piece (the dist/ftp
# directory of the piece): for each PDF, unpacked from the zip files where
# needed, the pages, a hash of each rendered page, the ink contacts between
# objects that should not touch (geom.py), the gaps between the staves and
# systems of each page in staff spaces, and the ink outside the page; for
# each MIDI file, its notes; and the SHA-256 of every file and zip member.
import sys
import os
import io
import csv
import zipfile
import hashlib
import collections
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


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    fcsv = open(os.path.join(out, "files.tsv"), "w")
    pcsv = open(os.path.join(out, "pages.tsv"), "w")
    ccsv = open(os.path.join(out, "contacts.tsv"), "w")
    gcsv = open(os.path.join(out, "gaps.tsv"), "w")
    mcsv = open(os.path.join(out, "midi.tsv"), "w")
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tx0\ty0\tx1\ty1\tbboxA\tbboxB", file=ccsv)
    print("key\tpage\twidth\theight\trender_md5\tobjects\tstaves\tsystems\tink_x0\tink_y0\tink_x1\tink_y1\toutside", file=pcsv)
    scsv = open(os.path.join(out, "systems.tsv"), "w")
    # Bar number printed at the start of each system, and the objects of a
    # system that run past the right end of its staves
    bcsv = open(os.path.join(out, "sysbars.tsv"), "w")
    ocsv = open(os.path.join(out, "overrun.tsv"), "w")
    print("key\tpage\tsystem\tx0\ttop\tbar", file=bcsv)
    print("key\tpage\tsystem\tstaff_x1\tcls\tname\tx0\ty0\tx1\ty1\tpast", file=ocsv)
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
            for page in doc:
                pno = page.number + 1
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
                    x0s, x1s, ssy = min(s['x0'] for s in sy), max(s['x1'] for s in sy), sy[0]['ss']
                    digs = sorted((o["geom"].bounds[0], o["name"]) for o in objs
                                  if o["cls"] == "text" and o["name"] in geom.DIGITS
                                  and top - 5 * ssy <= (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 <= top
                                  and x0s - 1 <= o["geom"].bounds[0] <= x0s + 6 * ssy)
                    num = "".join(str(sorted(geom.DIGITS, key=lambda n: ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"].index(n)).index(n)) for _, n in digs)
                    print(key, pno, si, f"{x0s:.2f}", f"{top:.2f}", num, sep="\t", file=bcsv)
                    for o in objs:
                        bb = o["geom"].bounds
                        if bb[2] > x1s + 1.0 and top - 0.5 <= (bb[1] + bb[3]) / 2 <= bot + 0.5:
                            print(key, pno, si, f"{x1s:.2f}", o["cls"], o["name"], *(f"{v:.2f}" for v in bb),
                                  f"{bb[2] - x1s:.2f}", sep="\t", file=ocsv)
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
                for c in geom.contacts(objs, TOL, staves):
                    a, b = c["a"], c["b"]
                    fb = lambda g: ",".join(f"{v:.2f}" for v in g.bounds)
                    print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.4f}", f"{c['dist']:.4f}",
                          *(f"{v:.2f}" for v in c["reg"]), fb(a["geom"]), fb(b["geom"]), sep="\t", file=ccsv)
            doc.close()
    for f in (fcsv, pcsv, ccsv, gcsv, mcsv, scsv, bcsv, ocsv):
        f.close()


if __name__ == "__main__":
    main()
