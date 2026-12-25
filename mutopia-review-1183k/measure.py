# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: measure.py PIECEDIR OUTDIR
#
# Measures the published files of one engraved piece (the dist/ftp
# directory of the piece), after measure.py of
# mutopia/2026-12-25-review-1182f: for each PDF, unpacked from the zip
# files where needed, the pages, the ink contacts between objects that
# should not touch (geomx.py, curves flattened to within 1e-4 pt), with
# each contact or near miss below NEAR pt measured again with both objects
# flattened to within 1e-6 pt, the point-and-click link of each of the two
# objects and of the note head nearest the contact, the gaps between the
# staves and systems of each page in staff spaces, the right end of the
# ink by each staff, and the ink outside the page; for each MIDI file, its
# notes; and the SHA-256 of every file and zip member.
import sys
import os
import io
import zipfile
import hashlib
import collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import mido
import shapely
import geomx as geom

TOL = 0.05
NEAR = 0.02
FINE = 1e-6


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


def short_uri(uri):
    """FILE:LINE:COL of a textedit URI, with FILE its base name."""
    if not uri.startswith("textedit://"):
        return uri
    rest = uri[len("textedit://"):]
    parts = rest.rsplit(":", 3)
    if len(parts) < 4:
        return rest
    path, line, col, _ = parts
    return f"{os.path.basename(path)}:{line}:{col}"


def link_of(o, links):
    """URI of the link whose rectangle best matches the bounds of O."""
    x0, y0, x1, y1 = o["geom"].bounds
    best, score = "", 0.0
    for r, uri in links:
        ix = min(x1, r[2]) - max(x0, r[0])
        iy = min(y1, r[3]) - max(y0, r[1])
        if ix <= 0 or iy <= 0:
            continue
        inter = ix * iy
        union = (x1 - x0) * (y1 - y0) + (r[2] - r[0]) * (r[3] - r[1]) - inter
        s = inter / union if union > 0 else 0
        if s > score:
            best, score = uri, s
    return (short_uri(best), score) if score >= 0.3 else ("", score)


def nearest_head(center, heads):
    cx, cy = center
    best, bd = "", None
    for (x0, y0, x1, y1), uri in heads:
        d = ((max(x0 - cx, 0, cx - x1)) ** 2 + (max(y0 - cy, 0, cy - y1)) ** 2) ** 0.5
        if bd is None or d < bd:
            best, bd = uri, d
    return best


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    fcsv = open(os.path.join(out, "files.tsv"), "w")
    pcsv = open(os.path.join(out, "pages.tsv"), "w")
    ccsv = open(os.path.join(out, "contacts.tsv"), "w")
    gcsv = open(os.path.join(out, "gaps.tsv"), "w")
    mcsv = open(os.path.join(out, "midi.tsv"), "w")
    scsv = open(os.path.join(out, "staves.tsv"), "w")
    kcsv = open(os.path.join(out, "curvestaff.tsv"), "w")
    acsv = open(os.path.join(out, "accidentals.tsv"), "w")
    head = "key\tpage\tclsA\tnameA\turiA\tclsB\tnameB\turiB\tarea\tdist\tfine_area\tfine_dist\tx0\ty0\tx1\ty1\tnear_head"
    print(head, file=ccsv)
    print(head, file=kcsv)
    print("key\tpage\tsystem\tstaff\ttop\tbottom\tss\tx0\tx1\tink_x1", file=scsv)
    print("key\tpage\twidth\theight\trender_md5\tobjects\tstaves\tsystems\tink_x0\tink_y0\tink_x1\tink_y1\toutside", file=pcsv)
    print("key\tpage\tsystem\tkind\tindex\tgap_ss\tss\ty_upper\ty_lower\tobjects_between", file=gcsv)
    print("key\ttpq\ttrack\tchannel\tnote\ton\toff\tvelocity", file=mcsv)
    print("key\tpage\tname\turi\tx0\ty0\tx1\ty1", file=acsv)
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
                links = []
                for ln in page.get_links():
                    uri = ln.get("uri") or ln.get("file") or ""
                    r = ln["from"]
                    links.append(((r.x0, r.y0, r.x1, r.y1), uri))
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
                for si, sy in enumerate(systs):
                    for ti, st in enumerate(sy):
                        band = [o["geom"].bounds[2] for o in objs
                                if st["top"] - 2 * st["ss"] <= (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 <= st["bottom"] + 2 * st["ss"]]
                        print(key, pno, si, ti, f"{st['top']:.2f}", f"{st['bottom']:.2f}", f"{st['ss']:.3f}",
                              f"{st['x0']:.2f}", f"{st['x1']:.2f}", f"{max(band) if band else 0:.2f}", sep="\t", file=scsv)
                print(key, pno, f"{W:.2f}", f"{H:.2f}", md5, len(objs), len(staves), len(systs),
                      *(f"{v:.2f}" for v in ink), outside, sep="\t", file=pcsv)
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
                heads = []
                for o in objs:
                    if o["cls"] == "head":
                        u, s = link_of(o, links)
                        if u:
                            heads.append((o["geom"].bounds, u))
                    if o["cls"] == "acc":
                        u, s = link_of(o, links)
                        print(key, pno, o["name"], u, *(f"{v:.3f}" for v in o["geom"].bounds), sep="\t", file=acsv)
                keep = []
                for wcsv, cs in ((ccsv, geom.contacts(objs, TOL, staves, keep)), (kcsv, None)):
                    rows = cs if cs is not None else keep
                    for c in rows:
                        a, b = c["a"], c["b"]
                        fa, fd = "", ""
                        if c["dist"] < NEAR and (c["area"] < 0.01):
                            try:
                                ga, gb = geom.refine(a, FINE), geom.refine(b, FINE)
                                inter = ga.intersection(gb)
                                fa = inter.area if not inter.is_empty else 0.0
                                fd = 0.0 if fa > 0 else ga.distance(gb)
                                fa, fd = f"{fa:.6g}", f"{fd:.6g}"
                            except Exception as e:
                                fa, fd = "ERR", repr(e)[:40]
                        ua, _ = link_of(a, links)
                        ub, _ = link_of(b, links)
                        print(key, pno, a["cls"], a["name"], ua, b["cls"], b["name"], ub, f"{c['area']:.6g}",
                              f"{c['dist']:.6g}", fa, fd, *(f"{v:.2f}" for v in c["reg"]),
                              nearest_head(c["center"], heads), sep="\t", file=wcsv)
            doc.close()
    for f in (fcsv, pcsv, ccsv, gcsv, mcsv, scsv, kcsv, acsv):
        f.close()


if __name__ == "__main__":
    main()
