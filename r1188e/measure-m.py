# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: measure.py PIECEDIR OUTDIR [JOBS]
#
# Measures the published files of one engraved piece (the dist/ftp
# directory of the piece), each PDF in a process of its own: for each PDF,
# unpacked from the zip files where needed, the pages and their ink
# bounds, the ink contacts between objects that should not touch
# (geom.py), each first found on polygons flattened within about 0.003 pt
# and then measured again within 2e-6 pt (contacts.tsv: distance 0 or a
# shared area; near.tsv: gaps under 0.05 pt, with a second measure on the
# exact curves for gaps under 0.01 pt), the gaps between the staves and
# systems of each page in staff spaces, each staff with the right end of
# the ink near it, and the source location of each touching object from
# the point-and-click links; for each MIDI file, its notes; and the
# SHA-256 of every file and zip member.
import sys
import os
import io
import zipfile
import hashlib
import collections
import multiprocessing
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import mido
import mido.midifiles.meta as _meta
import geom_m as geom

TOL = 0.05


class _Keys(dict):
    def __missing__(self, key):
        return "C"


# Key signatures of more than 7 sharps or flats, which LilyPond writes for
# some transposing parts
_meta._key_signature_decode = _Keys(_meta._key_signature_decode)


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
    """FILE:LINE:COL of a textedit URI, with FILE relative to the piece."""
    if not uri.startswith("textedit://"):
        return ""
    rest = uri[len("textedit://"):]
    parts = rest.rsplit(":", 3)
    if len(parts) < 4:
        return rest
    path, line, col = parts[0], parts[1], parts[2]
    marker = "/ly/"
    if marker in path:
        path = path.split(marker, 1)[1]
        path = path.split("/", 1)[1] if "/" in path else path
    return f"{path}:{line}:{col}"


def iou(a, b):
    x0, y0 = max(a[0], b[0]), max(a[1], b[1])
    x1, y1 = min(a[2], b[2]), min(a[3], b[3])
    if x1 < x0 or y1 < y0:
        return 0.0
    inter = (x1 - x0) * (y1 - y0)
    ua = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - inter
    return inter / ua if ua > 0 else 0.0


NOLINK = {"staff", "ledger", "bar", "brace", "brtip"}
DIGITS = {"zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"}


def link_of(o, links):
    """Source of the link whose rectangle best matches object O."""
    if o["cls"] in NOLINK:
        return ""
    b = o["geom"].bounds
    best, src = 0.0, ""
    for r, s in links:
        v = iou(b, r)
        if v > best:
            best, src = v, s
    return src if best >= 0.3 else ""


def staff_line_of(o, staves):
    """Index 0 to 4 of the staff line that object O is, top first, and the
    staff."""
    y = (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2
    x = (o["geom"].bounds[0] + o["geom"].bounds[2]) / 2
    for s in staves:
        if s["x0"] - 1 <= x <= s["x1"] + 1:
            for i, ly in enumerate(s["lines"]):
                if abs(y - ly) < 0.2:
                    return i, s
    return None, None


def depth(c):
    """Radius of the largest circle inside the shared area of a contact of
    small fine area, which tells an overlap from a flattening artifact."""
    if not (0 < c["farea"] < 1e-3):
        return ""
    try:
        inter = geom.fine(c["a"])[0].intersection(geom.fine(c["b"])[0])
        if inter.is_empty:
            return "0"
        parts = getattr(inter, "geoms", [inter])
        best = 0.0
        for g in parts:
            if g.geom_type != "Polygon" or g.area <= 0:
                continue
            try:
                r = geom.shapely.maximum_inscribed_circle(g, 1e-7).length
            except Exception:
                r = g.area / max(g.length, 1e-12)
            best = max(best, r)
        return f"{best:.7f}"
    except Exception as e:
        return "err"


def fmt_box(g):
    return ",".join(f"{v:.2f}" for v in g.bounds)


def main_staves(staves):
    """Staves less the incipits: a staff that lies left of another staff
    at the same height."""
    def over(s, t):
        return s["top"] < t["bottom"] + s["ss"] and t["top"] < s["bottom"] + s["ss"]
    return [s for s in staves
            if not any(t is not s and t["x0"] >= s["x1"] - 1 and over(s, t) for t in staves)]


def measure_pdf(arg):
    key, data, pnos = arg
    rows = collections.defaultdict(list)
    doc = pymupdf.open(stream=data, filetype="pdf")
    fonts = geom.FontCache(doc)
    for pn in pnos:
        page = doc[pn]
        pno = page.number + 1
        objs, staves, ss, erasers, unerased = geom.page_objects(doc, page, fonts.page_fonts(page.number))
        allstaves = staves
        mstaves = main_staves(staves)
        links = []
        for ln in page.get_links():
            uri = ln.get("uri") or ln.get("file") or ""
            r = ln["from"]
            s = short_uri(uri)
            if s:
                links.append(((r.x0, r.y0, r.x1, r.y1), s))
                rows["links"].append((key, pno, f"{r.x0:.2f}", f"{r.y0:.2f}", f"{r.x1:.2f}", f"{r.y1:.2f}", s))
        heads = [o for o in objs if o["cls"] == "head"]
        for h in heads:
            h["src_link"] = link_of(h, links)

        def note_of(o):
            """Source of the note of an accidental, the note head to its
            right, or of a flag, the note head nearest to it in x whose
            column it shares."""
            b = o["geom"].bounds
            cy = (b[1] + b[3]) / 2
            if o["cls"] == "acc":
                cand = [h for h in heads if h["geom"].bounds[0] >= b[2] - 0.6
                        and h["geom"].bounds[1] - 1.0 <= cy <= h["geom"].bounds[3] + 1.0]
                h = min(cand, key=lambda h: h["geom"].bounds[0] - b[2], default=None)
                return h["src_link"] if h is not None else ""
            if o["cls"] == "flag":
                own = link_of(o, links)
                if own:
                    return own
                cand = [h for h in heads if h["geom"].bounds[0] - 1.5 <= b[0] <= h["geom"].bounds[2] + 1.5]
                h = min(cand, key=lambda h: h["geom"].distance(o["geom"]), default=None)
                return h["src_link"] if h is not None else ""
            return ""
        if objs:
            bx = [o["geom"].bounds for o in objs]
            ink = (min(b[0] for b in bx), min(b[1] for b in bx), max(b[2] for b in bx), max(b[3] for b in bx))
        else:
            ink = (0, 0, 0, 0)
        W, H = page.rect.width, page.rect.height
        outside = int(ink[0] < 0 or ink[1] < 0 or ink[2] > W or ink[3] > H)
        systs = geom.systems(mstaves, objs)
        rows["incipits"].append((key, pno, len(allstaves) - len(mstaves)))
        # Ink right of the right end of the staves of its own system
        if systs:
            spans = []
            for sy in systs:
                s0 = sy[0]["ss"]
                spans.append((sy[0]["top"] - 6 * s0, sy[-1]["bottom"] + 9 * s0, max(s["x1"] for s in sy), sy))
            for o in objs:
                b = o["geom"].bounds
                cy = (b[1] + b[3]) / 2
                cand = [sp for sp in spans if sp[0] <= cy <= sp[1]]
                if not cand:
                    continue
                sp = min(cand, key=lambda sp: abs(cy - (sp[3][0]["top"] + sp[3][-1]["bottom"]) / 2))
                if b[2] > sp[2] + 0.005:
                    rows["overrun"].append((key, pno, systs.index(sp[3]), f"{sp[2]:.3f}", o["cls"], o["name"],
                                            fmt_box(o["geom"]), f"{b[2] - sp[2]:.3f}", link_of(o, links)))
        for si, sy in enumerate(systs):
            for ti, st in enumerate(sy):
                band = [o for o in objs
                        if st["top"] - 2 * st["ss"] <= (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2 <= st["bottom"] + 2 * st["ss"]]
                far = max(band, key=lambda o: o["geom"].bounds[2]) if band else None
                rows["staves"].append((key, pno, si, ti, f"{st['top']:.2f}", f"{st['bottom']:.2f}", f"{st['ss']:.3f}",
                                       f"{st['x0']:.2f}", f"{st['x1']:.2f}",
                                       f"{far['geom'].bounds[2]:.2f}" if far else "0",
                                       f"{far['cls']}:{far['name']}" if far else "",
                                       link_of(far, links) if far else ""))
        rows["pages"].append((key, pno, f"{W:.2f}", f"{H:.2f}", len(objs), len(staves), len(systs),
                              *(f"{v:.2f}" for v in ink), outside))
        # Ink outside the paper, object by object
        for o in objs:
            b = o["geom"].bounds
            if b[0] < 0 or b[1] < 0 or b[2] > W or b[3] > H:
                rows["outside"].append((key, pno, o["cls"], o["name"], fmt_box(o["geom"]), link_of(o, links)))
        prev_last = None
        for si, sy in enumerate(systs):
            if prev_last is not None:
                a, b = prev_last, sy[0]
                rows["gaps"].append((key, pno, si, "system", 0, f"{(b['top'] - a['bottom']) / a['ss']:.5f}", f"{a['ss']:.5f}",
                                     f"{a['bottom']:.4f}", f"{b['top']:.4f}", f"{b['ss']:.5f}"))
            for ti in range(1, len(sy)):
                a, b = sy[ti - 1], sy[ti]
                rows["gaps"].append((key, pno, si, "staff", ti, f"{(b['top'] - a['bottom']) / a['ss']:.5f}", f"{a['ss']:.5f}",
                                     f"{a['bottom']:.4f}", f"{b['top']:.4f}", f"{b['ss']:.5f}"))
            prev_last = sy[-1]

        def describe(c, table):
            a, b = c["a"], c["b"]
            cx, cy = c["center"]
            near_head = min(heads, key=lambda h: h["geom"].distance(geom.shapely.Point(cx, cy)), default=None)
            extra = []
            for o in (a, b):
                if o["cls"] == "staff":
                    i, s = staff_line_of(o, staves)
                    extra.append(f"line{i}" if i is not None else "line?")
                elif o["cls"] == "fing" or (o["cls"] == "text" and o["name"] in DIGITS):
                    st = geom.staff_for((o["geom"].bounds[0] + o["geom"].bounds[2]) / 2,
                                        (o["geom"].bounds[1] + o["geom"].bounds[3]) / 2, staves, 3 * ss)
                    if st:
                        inside = st["top"] <= o["geom"].bounds[1] and o["geom"].bounds[3] <= st["bottom"]
                        extra.append("inside" if inside else "outside")
                    else:
                        extra.append("nostaff")
                else:
                    extra.append("")
            rows[table].append((key, pno, a["cls"], a["name"], b["cls"], b["name"],
                                f"{c['area']:.5f}", f"{c['dist']:.5f}", f"{c['farea']:.6f}", f"{c['fdist']:.6f}",
                                "" if c["second"] is None else f"{c['second']:.6f}",
                                f"{cx:.2f}", f"{cy:.2f}", fmt_box(a["geom"]), fmt_box(b["geom"]),
                                link_of(a, links), link_of(b, links),
                                near_head["src_link"] if near_head is not None else "", extra[0], extra[1],
                                note_of(a) or note_of(b), int(c.get("ownstem", False)), depth(c)))

        keep, near = [], []
        found = geom.contacts(objs, TOL, staves, keep, near)
        for c in found:
            describe(c, "contacts")
        # Contacts of the ink as drawn, under any white object
        for seq, eg in erasers:
            rows["erasers"].append((key, pno, seq, fmt_box(eg), f"{eg.area:.4f}"))
        if erasers:
            seen = {frozenset((c["a"]["oid"], c["b"]["oid"])) for c in found}
            for c in geom.contacts(unerased, TOL, staves, [], []):
                if frozenset((c["a"]["oid"], c["b"]["oid"])) not in seen:
                    describe(c, "whiteout")
        # Every object right of the right end of the staves of the page
        if staves:
            right = max(s["x1"] for s in staves)
            for o in objs:
                b = o["geom"].bounds
                if b[2] > right + 0.25:
                    rows["right"].append((key, pno, f"{right:.2f}", o["cls"], o["name"], fmt_box(o["geom"]),
                                          f"{b[2] - right:.3f}", link_of(o, links)))
        for c in near:
            describe(c, "near")
        for c in keep:
            a, b = c["a"], c["b"]
            rows["curvestaff"].append((key, pno, a["cls"], b["cls"], f"{c['area']:.4f}", f"{c['dist']:.4f}",
                                       f"{c['center'][0]:.2f}", f"{c['center'][1]:.2f}", link_of(a, links)))
    doc.close()
    return rows


HEADERS = {
    "pages": "key\tpage\twidth\theight\tobjects\tstaves\tsystems\tink_x0\tink_y0\tink_x1\tink_y1\toutside",
    "staves": "key\tpage\tsystem\tstaff\ttop\tbottom\tss\tx0\tx1\tink_x1\tink_obj\tink_src",
    "gaps": "key\tpage\tsystem\tkind\tindex\tgap_ss\tss\ty_upper\ty_lower\tss_lower",
    "contacts": "key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tfarea\tfdist\tsecond\tcx\tcy\tbboxA\tbboxB\tsrcA\tsrcB\tsrcHead\textraA\textraB\tsrcNote\townstem\tdepth",
    "near": "key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tfarea\tfdist\tsecond\tcx\tcy\tbboxA\tbboxB\tsrcA\tsrcB\tsrcHead\textraA\textraB\tsrcNote\townstem\tdepth",
    "whiteout": "key\tpage\tclsA\tnameA\tclsB\tnameB\tarea\tdist\tfarea\tfdist\tsecond\tcx\tcy\tbboxA\tbboxB\tsrcA\tsrcB\tsrcHead\textraA\textraB\tsrcNote\townstem\tdepth",
    "erasers": "key\tpage\tseqno\tbbox\tarea",
    "right": "key\tpage\tstaff_x1\tcls\tname\tbbox\tpast\tsrc",
    "curvestaff": "key\tpage\tclsA\tclsB\tarea\tdist\tcx\tcy\tsrcA",
    "overrun": "key\tpage\tsystem\tstaff_x1\tcls\tname\tbbox\tpast\tsrc",
    "incipits": "key\tpage\tn",
    "outside": "key\tpage\tcls\tname\tbbox\tsrc",
    "links": "key\tpage\tx0\ty0\tx1\ty1\tsrc",
}


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    jobs = int(sys.argv[3]) if len(sys.argv) > 3 else os.cpu_count()
    os.makedirs(out, exist_ok=True)
    pdfs = []
    with open(os.path.join(out, "files.tsv"), "w") as fcsv, open(os.path.join(out, "midi.tsv"), "w") as mcsv:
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
            elif key.endswith(".pdf"):
                n = pymupdf.open(stream=data, filetype="pdf").page_count
                for i in range(0, n, 4):
                    pdfs.append((key, data, list(range(i, min(n, i + 4)))))
    files = {t: open(os.path.join(out, f"{t}.tsv"), "w") for t in HEADERS}
    for t, f in files.items():
        print(HEADERS[t], file=f)
    with multiprocessing.Pool(jobs) as pool:
        for rows in pool.imap_unordered(measure_pdf, pdfs):
            for t, rs in rows.items():
                for r in rs:
                    print(*r, sep="\t", file=files[t])
    for f in files.values():
        f.close()


if __name__ == "__main__":
    main()
