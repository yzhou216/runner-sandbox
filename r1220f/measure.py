# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: measure.py PIECEDIR OUTDIR
#
# Measures the published files of one engraved piece (its dist/ftp
# directory), with PDFs and MIDI files unpacked from the zip files:
#
#   files.tsv     every file and zip member with its SHA-256
#   pages.tsv     each page with the MD5 of its rendering and its ink box
#   contacts.tsv  ink contacts (distance 0 or shared area) between objects
#                 that should not touch, and near misses under 0.02 pt,
#                 each with the source of the nearest note head and of the
#                 two objects (point-and-click links); every pair under
#                 0.02 pt is measured again with outlines flattened to
#                 1000 chords per curve
#   hidden.tsv    contacts that a white object hides
#   gaps.tsv      gaps between the facing outer staff lines of consecutive
#                 staves of a system and of consecutive systems, in the
#                 staff space of the upper staff, centre to centre
#   systems.tsv   right end of the staff lines and of the ink of each system
#   outside.tsv   objects with ink outside the page
#   midi.tsv      MIDI notes; midimeta.tsv the meta events (lyrics, text,
#                 key signatures, tempo)
import sys
import os
import io
import re
import zipfile
import hashlib
import collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import mido
import mido.midifiles.meta as _meta


class _Keys(dict):
    def __missing__(self, key):
        return "C"


# Key signatures beyond 7 sharps or flats, which LilyPond writes for
# \transposition ais, are read as C major.
_meta._key_signature_decode = _Keys(_meta._key_signature_decode)
import shapely
import geom

TOL = 0.05
NEAR = 0.02
FINE_N, FINE_Q = 1000, 64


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


def midi_rows(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    notes, meta = [], []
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
                    notes.append((ti, msg.channel, msg.note, s, t, v))
            elif msg.is_meta and msg.type in ("lyrics", "text", "marker", "key_signature", "time_signature",
                                               "set_tempo", "track_name", "instrument_name", "cue_marker"):
                d = {k: v for k, v in msg.dict().items() if k not in ("type", "time")}
                meta.append((ti, t, msg.type, repr(sorted(d.items()))))
            elif msg.type in ("program_change", "control_change"):
                meta.append((ti, t, msg.type, repr(sorted((k, v) for k, v in msg.dict().items() if k not in ("type", "time")))))
        for (ch, n), q in on.items():
            for s, v in q:
                notes.append((ti, ch, n, s, -1, v))
    return mf.ticks_per_beat, sorted(notes), meta


URI = re.compile(r"textedit://(.*):(\d+):(\d+):(\d+)$")


def short_src(uri):
    m = URI.match(uri or "")
    if not m:
        return ""
    path = m.group(1)
    i = path.rfind("-lys/")
    rel = path[i + 5:] if i >= 0 else os.path.basename(path)
    return f"{rel}:{m.group(2)}:{m.group(3)}"


def page_links(page):
    out = []
    for ln in page.get_links():
        uri = ln.get("uri") or ln.get("file") or ""
        if uri.startswith("textedit://"):
            r = ln["from"]
            out.append(((r.x0, r.y0, r.x1, r.y1), short_src(uri)))
    return out


def obj_src(o, links):
    """Source of the link whose rectangle best matches the box of O."""
    x0, y0, x1, y1 = o["geom"].bounds
    a = max((x1 - x0) * (y1 - y0), 1e-6)
    best, bs = 0.0, ""
    for (u0, v0, u1, v1), s in links:
        ix = max(0.0, min(x1, u1) - max(x0, u0))
        iy = max(0.0, min(y1, v1) - max(y0, v0))
        inter = ix * iy
        if inter <= 0:
            continue
        b = max((u1 - u0) * (v1 - v0), 1e-6)
        iou = inter / (a + b - inter)
        if iou > best:
            best, bs = iou, s
    return bs if best > 0.3 else ""


def fine_pair(a, b):
    ga = geom.rebuild(a, FINE_N, FINE_Q)
    gb = geom.rebuild(b, FINE_N, FINE_Q)
    inter = ga.intersection(gb)
    area = inter.area if not inter.is_empty else 0.0
    dist = 0.0 if area > 0 else ga.distance(gb)
    return area, dist


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    F = {n: open(os.path.join(out, n + ".tsv"), "w") for n in
         ("files", "pages", "contacts", "hidden", "natural", "gaps", "systems", "outside", "midi", "midimeta")}
    hdr = "key\tpage\tclsA\tnameA\tclsB\tnameB\tcontact\tarea\tdist\tfine\tx0\ty0\tx1\ty1\thead\tsrcA\tsrcB\tbboxA\tbboxB"
    print(hdr, file=F["contacts"])
    print(hdr, file=F["hidden"])
    print(hdr, file=F["natural"])
    print("key\tsize\tsha256", file=F["files"])
    print("key\tpage\twidth\theight\trender_md5\tobjects\tstaves\tsystems\tink_x0\tink_y0\tink_x1\tink_y1", file=F["pages"])
    print("key\tpage\tsystem\tkind\tindex\tgap_ss\tss_upper\tss_lower\ty_upper\ty_lower\tedge_gap_ss", file=F["gaps"])
    print("key\tpage\tsystem\tstaves\tstaff_x1\tstaff_ink_x1\tink_x1\texcess\tcls\tname\tsrc", file=F["systems"])
    print("key\tpage\tcls\tname\tx0\ty0\tx1\ty1\tsrc", file=F["outside"])
    print("key\ttpq\ttrack\tchannel\tnote\ton\toff\tvelocity", file=F["midi"])
    print("key\ttrack\ttime\ttype\tdata", file=F["midimeta"])
    for key, data in members(piecedir):
        print(key, len(data), hashlib.sha256(data).hexdigest(), sep="\t", file=F["files"])
        if key.endswith(".mid"):
            try:
                tpq, notes, meta = midi_rows(data)
                for r in notes:
                    print(key, tpq, *r, sep="\t", file=F["midi"])
                for r in meta:
                    print(key, *r, sep="\t", file=F["midimeta"])
            except Exception as e:
                print(key, "ERROR", repr(e), sep="\t", file=F["midi"])
            continue
        if not key.endswith(".pdf"):
            continue
        doc = pymupdf.open(stream=data, filetype="pdf")
        fonts = geom.FontCache(doc)
        for page in doc:
            pno = page.number + 1
            objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, fonts.page_fonts(page.number))
            links = page_links(page)
            pix = page.get_pixmap(matrix=pymupdf.Matrix(1, 1), colorspace=pymupdf.csGRAY, alpha=False)
            md5 = hashlib.md5(pix.samples).hexdigest()
            W, H = page.rect.width, page.rect.height
            bx = [o["geom"].bounds for o in objs]
            ink = (min(b[0] for b in bx), min(b[1] for b in bx), max(b[2] for b in bx), max(b[3] for b in bx)) if bx else (0, 0, 0, 0)
            systs = geom.systems(staves, objs)
            print(key, pno, f"{W:.2f}", f"{H:.2f}", md5, len(objs), len(staves), len(systs), *(f"{v:.3f}" for v in ink),
                  sep="\t", file=F["pages"])
            for o in objs:
                x0, y0, x1, y1 = o["geom"].bounds
                if x0 < 0 or y0 < 0 or x1 > W or y1 > H:
                    print(key, pno, o["cls"], o["name"], f"{x0:.3f}", f"{y0:.3f}", f"{x1:.3f}", f"{y1:.3f}", obj_src(o, links),
                          sep="\t", file=F["outside"])
            # Gaps between facing outer staff lines
            staffobjs = [o for o in objs if o["cls"] == "staff"]

            def lw_of(st):
                ws = [o["geom"].bounds[3] - o["geom"].bounds[1] for o in staffobjs
                      if abs((o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 - st["top"]) < 0.3
                      and abs(o["geom"].bounds[0] - st["x0"]) < 1.5]
                return min(ws) if ws else 0.0
            prev = None
            for si, sy in enumerate(systs):
                pairs = []
                if prev is not None:
                    pairs.append(("system", 0, prev, sy[0]))
                for ti in range(1, len(sy)):
                    pairs.append(("staff", ti, sy[ti - 1], sy[ti]))
                for kind, ti, a, b in pairs:
                    g = (b["top"] - a["bottom"]) / a["ss"]
                    eg = (b["top"] - a["bottom"] - lw_of(a)) / a["ss"]
                    print(key, pno, si, kind, ti, f"{g:.4f}", f"{a['ss']:.4f}", f"{b['ss']:.4f}", f"{a['bottom']:.3f}",
                          f"{b['top']:.3f}", f"{eg:.4f}", sep="\t", file=F["gaps"])
                prev = sy[-1]
                # Right end of the system
                top = sy[0]["top"] - 6 * sy[0]["ss"]
                bot = sy[-1]["bottom"] + 6 * sy[-1]["ss"]
                if si + 1 < len(systs):
                    bot = min(bot, (sy[-1]["bottom"] + systs[si + 1][0]["top"]) / 2)
                if si > 0:
                    top = max(top, (systs[si - 1][-1]["bottom"] + sy[0]["top"]) / 2)
                sx1 = max(s["x1"] for s in sy)
                sink = [o["geom"].bounds[2] for o in staffobjs
                        if any(abs((o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 - ly) < 0.3 for s in sy for ly in s["lines"])]
                sink_x1 = max(sink) if sink else sx1
                band = [o for o in objs if o["cls"] != "staff" and top <= (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 <= bot]
                if band:
                    m = max(band, key=lambda o: o["geom"].bounds[2])
                    ix1 = m["geom"].bounds[2]
                    print(key, pno, si, len(sy), f"{sx1:.3f}", f"{sink_x1:.3f}", f"{ix1:.3f}", f"{ix1 - sink_x1:.4f}",
                          m["cls"], m["name"], obj_src(m, links), sep="\t", file=F["systems"])
            # Contacts
            heads = [o for o in objs if o["cls"] == "head"]
            htree = shapely.STRtree([h["geom"] for h in heads]) if heads else None
            hsrc = {}

            def head_of(pt):
                if htree is None:
                    return ""
                i = int(htree.nearest(shapely.Point(pt)))
                if i not in hsrc:
                    hsrc[i] = obj_src(heads[i], links)
                return hsrc[i]
            fb = lambda g: ",".join(f"{v:.3f}" for v in g.bounds)

            def emit(cs, fh, seen=None):
                for c in cs:
                    a, b = c["a"], c["b"]
                    area, dist, fine = c["area"], c["dist"], 0
                    if (area == 0 and dist < NEAR) or 0 < area < 0.01:
                        try:
                            area, dist = fine_pair(a, b)
                            fine = 1
                        except Exception:
                            fine = -1
                    contact = int(area > 0 or dist == 0)
                    if not contact and dist >= NEAR:
                        continue
                    if seen is not None:
                        if any(sa == a["cls"] and sb == b["cls"] and abs(sc[0] - c["center"][0]) < 0.6
                               and abs(sc[1] - c["center"][1]) < 0.6 for sa, sb, sc in seen):
                            continue
                    print(key, pno, a["cls"], a["name"], b["cls"], b["name"], contact, f"{area:.6f}", f"{dist:.6f}", fine,
                          *(f"{v:.3f}" for v in c["reg"]), head_of(c["center"]), obj_src(a, links), obj_src(b, links),
                          fb(a["geom"]), fb(b["geom"]), sep="\t", file=fh)
            keep = []
            cs = geom.contacts(objs, TOL, staves, keep)
            emit(cs, F["contacts"])
            emit(keep, F["natural"])
            if erasers:
                seen = [(c["a"]["cls"], c["b"]["cls"], c["center"]) for c in cs]
                emit(geom.contacts(unerased, TOL, staves), F["hidden"], seen)
        doc.close()
    for f in F.values():
        f.close()


if __name__ == "__main__":
    main()
