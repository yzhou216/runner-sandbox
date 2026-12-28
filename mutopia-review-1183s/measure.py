# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: measure.py PIECEDIR OUTDIR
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
    hcsv = open(os.path.join(out, "hidden.tsv"), "w")
    mcsv = open(os.path.join(out, "midi.tsv"), "w")
    scsv = open(os.path.join(out, "staves.tsv"), "w")
    kcsv = open(os.path.join(out, "curvestaff.tsv"), "w")
    fncsv = open(os.path.join(out, "fine.tsv"), "w")
    lcsv = open(os.path.join(out, "lyrics.tsv"), "w")
    print("key\ttrack\ttime\ttype\ttext", file=lcsv)
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tfine_area\tfine_dist\tx\ty", file=fncsv)
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tx0\ty0\tx1\ty1\tbboxA\tbboxB", file=kcsv)
    print("key\tpage\tsystem\tstaff\ttop\tbottom\tss\tx0\tx1\tink_x1", file=scsv)
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tx0\ty0\tx1\ty1\tbboxA\tbboxB", file=ccsv)
    print("key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tx0\ty0\tx1\ty1\tbboxA\tbboxB", file=hcsv)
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
            try:
                mf = mido.MidiFile(file=io.BytesIO(data))
                for ti, tr in enumerate(mf.tracks):
                    t = 0
                    for msg in tr:
                        t += msg.time
                        if msg.is_meta and msg.type in ("lyrics", "text", "marker", "key_signature", "instrument_name", "track_name"):
                            val = getattr(msg, "text", None) or getattr(msg, "key", None) or getattr(msg, "name", "")
                            print(key, ti, t, msg.type, repr(val), sep="\t", file=lcsv)
            except Exception as e:
                print(key, "ERROR", repr(e), sep="\t", file=lcsv)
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
                seen = []
                keep = []
                geom_contacts = geom.contacts(objs, TOL, staves, keep)
                for c in geom_contacts:
                    a, b = c["a"], c["b"]
                    seen.append((a["cls"], b["cls"], c["center"]))
                    print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.6f}", f"{c['dist']:.6f}",
                          *(f"{v:.2f}" for v in c["reg"]), fb(a["geom"]), fb(b["geom"]), sep="\t", file=ccsv)
                # Fine geometry for the contacts that are near misses or
                # touch with a tiny area: paths and glyphs flattened with
                # 512 segments a curve and round ends with 256 a quarter
                near = [c for c in geom_contacts if c["area"] < 0.01]
                if near:
                    try:
                        geom.NSEG, geom.QSEGS = 512, 256
                        objs2, *_ = geom.page_objects(doc, page, geom.FontCache(doc).page_fonts(page.number))
                    finally:
                        geom.NSEG, geom.QSEGS = 24, 6
                    for c in near:
                        i, j = c["ij"]
                        if len(objs2) != len(objs) or objs2[i]["cls"] != objs[i]["cls"] or objs2[j]["cls"] != objs[j]["cls"]:
                            fa, fd = "nan", "nan"
                        else:
                            ga, gb = objs2[i]["geom"], objs2[j]["geom"]
                            inter = ga.intersection(gb)
                            fa = f"{(inter.area if not inter.is_empty else 0.0):.7f}"
                            fd = f"{ga.distance(gb):.7f}"
                        a, b = c["a"], c["b"]
                        print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.7f}", f"{c['dist']:.7f}",
                              fa, fd, f"{c['center'][0]:.2f}", f"{c['center'][1]:.2f}", sep="\t", file=fncsv)
                for c in keep:
                    a, b = c["a"], c["b"]
                    print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.6f}", f"{c['dist']:.6f}",
                          *(f"{v:.2f}" for v in c["reg"]), fb(a["geom"]), fb(b["geom"]), sep="\t", file=kcsv)
                # Contacts that only the objects as drawn have, where a
                # white object, such as a whiteout box, covers one of them
                if erasers:
                    for c in geom.contacts(unerased, TOL, staves):
                        a, b = c["a"], c["b"]
                        if any(sa == a["cls"] and sb == b["cls"] and abs(sc[0] - c["center"][0]) < 0.6
                               and abs(sc[1] - c["center"][1]) < 0.6 for sa, sb, sc in seen):
                            continue
                        print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.6f}", f"{c['dist']:.6f}",
                              *(f"{v:.2f}" for v in c["reg"]), fb(a["geom"]), fb(b["geom"]), sep="\t", file=hcsv)
            doc.close()
    for f in (fcsv, pcsv, ccsv, gcsv, mcsv, hcsv, scsv, kcsv, fncsv, lcsv):
        f.close()


if __name__ == "__main__":
    main()
