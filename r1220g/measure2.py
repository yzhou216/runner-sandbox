# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: measure2.py PIECEDIR OUTDIR
#
# Measures the published files of one engraved piece (the dist/ftp
# directory of the piece), after measure.py of
# mutopia/2026-12-25-review-1182f: for each PDF, unpacked from the zip
# files where needed, each page with a hash of its rendering and its ink
# box against the paper; each staff with its right end and the right end
# of the ink of its system; the gaps between the staves and systems in
# staff spaces of the upper staff and of the lower; the contacts and near
# misses on the fine geometry of geom2.py, each with the point-and-click
# source of the nearest note head; and for each MIDI file its notes.
import sys
import os
import io
import zipfile
import hashlib
import collections
import re
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import mido
import geom2 as geom


def members(piecedir):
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


URI = re.compile(r"textedit://(.*?):(\d+):(\d+)(?::(\d+))?$")


def page_links(page, ss):
    """Links of the page as (rect, file, line, col), and those with the size
    of a note head."""
    out, heads = [], []
    for ln in page.get_links():
        uri = ln.get("uri") or ln.get("file") or ""
        m = URI.search(uri)
        if not m:
            continue
        r = ln["from"]
        src = (os.path.basename(m.group(1)), int(m.group(2)), int(m.group(3)))
        out.append((r, src))
        if 0.7 * ss <= r.height <= 1.5 * ss and 0.9 * ss <= r.width <= 2.2 * ss:
            heads.append((r, src))
    return out, heads


def nearest(links, x, y):
    best = None
    for r, src in links:
        dx = max(r.x0 - x, 0, x - r.x1)
        dy = max(r.y0 - y, 0, y - r.y1)
        d = (dx * dx + dy * dy) ** 0.5
        if best is None or d < best[0]:
            best = (d, src)
    if best is None:
        return "", ""
    f, l, c = best[1]
    return f"{f}:{l}:{c}", f"{best[0]:.2f}"


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    w = lambda name: open(os.path.join(out, name), "w")
    fcsv, pcsv, ccsv, ncsv, gcsv, mcsv, scsv, hcsv = (w(n) for n in (
        "files.tsv", "pages.tsv", "contacts.tsv", "normal.tsv", "gaps.tsv", "midi.tsv", "staves.tsv", "near.tsv"))
    chead = "key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tcurve_dist\tx0\ty0\tx1\ty1\tkind\twhiteout\tlines\thead_src\thead_d\tany_src\tbboxA\tbboxB"
    for f in (ccsv, ncsv, hcsv):
        print(chead, file=f)
    print("key\tpage\tsystem\tstaff\ttop\tbottom\tss\tx0\tx1\tsys_ink_x1\tink_cls\tink_name\tink_src", file=scsv)
    print("key\tpage\twidth\theight\trender_md5\tobjects\tstaves\tsystems\tink_x0\tink_y0\tink_x1\tink_y1\toutside\tout_cls", file=pcsv)
    print("key\tpage\tsystem\tkind\tindex\tgap_ss_upper\tgap_ss_lower\tss_upper\tss_lower\ty_upper\ty_lower", file=gcsv)
    print("key\ttpq\ttrack\tchannel\tnote\ton\toff\tvelocity", file=mcsv)
    for key, data in members(piecedir):
        print(f"{key}\t{len(data)}\t{hashlib.sha256(data).hexdigest()}", file=fcsv)
        if key.endswith(".mid"):
            try:
                tpq, rows = midi_notes(data)
                for r in rows:
                    print(key, tpq, *r, sep="\t", file=mcsv)
            except Exception as e:
                print(key, "ERROR", repr(e), sep="\t", file=mcsv)
            continue
        if not key.endswith(".pdf"):
            continue
        doc = pymupdf.open(stream=data, filetype="pdf")
        fonts = geom.FontCache(doc)
        for page in doc:
            pno = page.number + 1
            objs, staves, ss, erasers = geom.page_objects(doc, page, fonts.page_fonts(page.number))
            links, heads = page_links(page, ss)
            pix = page.get_pixmap(matrix=pymupdf.Matrix(1, 1), colorspace=pymupdf.csGRAY, alpha=False)
            md5 = hashlib.md5(pix.samples).hexdigest()
            W, H = page.rect.width, page.rect.height
            if objs:
                bx = [o["geom"].bounds for o in objs]
                ink = (min(b[0] for b in bx), min(b[1] for b in bx), max(b[2] for b in bx), max(b[3] for b in bx))
            else:
                ink = (0, 0, 0, 0)
            outc = sorted({o["cls"] + ":" + o["name"] for o in objs
                           if o["geom"].bounds[0] < 0 or o["geom"].bounds[1] < 0
                           or o["geom"].bounds[2] > W or o["geom"].bounds[3] > H})
            print(key, pno, f"{W:.2f}", f"{H:.2f}", md5, len(objs), len(staves), 0,
                  *(f"{v:.3f}" for v in ink), int(bool(outc)), ",".join(outc), sep="\t", file=pcsv)
            systs = geom.systems(staves, objs)
            # Each staff with the right end of the ink of its system: the
            # objects whose centre lies between the middle of the gap above
            # the system and the middle of the gap below
            bands = []
            for si, sy in enumerate(systs):
                top = sy[0]["top"] - 4 * sy[0]["ss"] if si == 0 else (systs[si - 1][-1]["bottom"] + sy[0]["top"]) / 2
                bot = sy[-1]["bottom"] + 4 * sy[-1]["ss"] if si == len(systs) - 1 else (sy[-1]["bottom"] + systs[si + 1][0]["top"]) / 2
                bands.append((top, bot))
            for si, sy in enumerate(systs):
                top, bot = bands[si]
                inband = [o for o in objs if top <= (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 <= bot]
                mx = max(inband, key=lambda o: o["geom"].bounds[2]) if inband else None
                src = ""
                if mx is not None:
                    b = mx["geom"].bounds
                    src = nearest(links, b[2], (b[1] + b[3]) / 2)[0]
                for ti, st in enumerate(sy):
                    print(key, pno, si, ti, f"{st['top']:.3f}", f"{st['bottom']:.3f}", f"{st['ss']:.4f}",
                          f"{st['x0']:.3f}", f"{st['x1']:.3f}",
                          f"{mx['geom'].bounds[2]:.3f}" if mx else "", mx["cls"] if mx else "", mx["name"] if mx else "",
                          src, sep="\t", file=scsv)
            prev = None
            for si, sy in enumerate(systs):
                if prev is not None:
                    a, b = prev, sy[0]
                    g = b["top"] - a["bottom"]
                    print(key, pno, si, "system", 0, f"{g / a['ss']:.4f}", f"{g / b['ss']:.4f}", f"{a['ss']:.4f}",
                          f"{b['ss']:.4f}", f"{a['bottom']:.3f}", f"{b['top']:.3f}", sep="\t", file=gcsv)
                for ti in range(1, len(sy)):
                    a, b = sy[ti - 1], sy[ti]
                    g = b["top"] - a["bottom"]
                    print(key, pno, si, "staff", ti, f"{g / a['ss']:.4f}", f"{g / b['ss']:.4f}", f"{a['ss']:.4f}",
                          f"{b['ss']:.4f}", f"{a['bottom']:.3f}", f"{b['top']:.3f}", sep="\t", file=gcsv)
                prev = sy[-1]
            rows, normal = geom.contacts(objs, staves, erasers)
            fb = lambda g: ",".join(f"{v:.3f}" for v in g.bounds)
            for c in rows + normal:
                a, b = c["a"], c["b"]
                lines = c.get("lines", "")
                if not lines and "staff" in (a["cls"], b["cls"]):
                    lines = ",".join(str(i) for _, i in geom.touched_lines(None, None, staves, c["reg"]))
                hs, hd = nearest(heads, *c["center"])
                asrc, _ = nearest(links, *c["center"])
                cd = c.get("curve_dist")
                f = ncsv if c["kind"] else (ccsv if c["dist"] == 0 else hcsv)
                print(key, pno, a["cls"], a["name"], b["cls"], b["name"], f"{c['area']:.6f}", f"{c['dist']:.6f}",
                      "" if cd is None else f"{cd:.6f}", *(f"{v:.3f}" for v in c["reg"]), c["kind"], c["whiteout"],
                      lines, hs, hd, asrc, fb(a["geom"]), fb(b["geom"]), sep="\t", file=f)
        doc.close()
    for f in (fcsv, pcsv, ccsv, ncsv, gcsv, mcsv, scsv, hcsv):
        f.close()


if __name__ == "__main__":
    main()
