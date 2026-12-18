# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Glyphs of one staff that overlap glyphs of the next staff on the same
# page, in the PDFs of LilyPond, as a check for collisions between staves
# and between systems.  A glyph is a character of an embedded font, such as
# a note head, a flag, an accidental, a dynamic, a fingering, or a letter of
# a text or a lyric, with the box of its outline from the font and its name
# in the font.  Lines, such as stems, beams, slurs, and hairpins, are left
# out, since a stem or a beam joins the staves of a cross-staff note on
# purpose.  Each glyph is assigned to the staff nearest to its centre, and a
# glyph that reaches into the staff lines of two staves is left out.  For
# each pair of adjacent staves, the script lists the glyphs of the upper
# staff whose boxes overlap those of the lower staff by more than TOL points
# in both directions, except a flag and the note head on its own stem and
# two glyphs of one text span, such as the letters of a word or a dynamic,
# and, for each, the area in which their outlines, filled and rasterized at
# RES points per pixel, overlap.  A pair whose boxes overlap but whose ink
# does not, such as an italic f beside a flag, has an ink overlap of 0.
# Needs pymupdf and fontTools.
import io, sys, zipfile
import pymupdf
from fontTools.cffLib import CFFFontSet
from fontTools.pens.basePen import BasePen
from fontTools.pens.boundsPen import BoundsPen
from fontTools.ttLib import TTFont
from gaps import staves, systems

TOL = 0.2
RES = 0.02


class Font:
    """Glyph names and outline boxes, in units of the em, of one font"""

    def __init__(self, buf, ext):
        self.names, self.boxes = [], {}
        if ext == "cff":
            cff = CFFFontSet()
            cff.decompile(io.BytesIO(buf), None)
            top = cff[cff.fontNames[0]]
            cs, scale = top.CharStrings, top.FontMatrix[0]
            self.names = list(top.charset)
            self.scale = scale
            self.draw = lambda n, pen: cs[n].draw(pen)
            for n in self.names:
                b = cs[n].calcBounds(cs)
                self.boxes[n] = tuple(v * scale for v in b) if b else None
        else:
            tt = TTFont(io.BytesIO(buf))
            self.names = tt.getGlyphOrder()
            upm = tt["head"].unitsPerEm
            gs = tt.getGlyphSet()
            self.scale = 1 / upm
            self.draw = lambda n, pen: gs[n].draw(pen)
            for n in self.names:
                pen = BoundsPen(gs)
                gs[n].draw(pen)
                self.boxes[n] = tuple(v / upm for v in pen.bounds) if pen.bounds else None


def fonts(doc, pno, cache):
    out = {}
    for xref, ext, typ, base, name, enc in doc.get_page_fonts(pno):
        key = base.split("+", 1)[-1]
        if xref not in cache:
            try:
                fb = doc.extract_font(xref)
                cache[xref] = Font(fb[3], fb[1]) if fb[3] else None
            except Exception as e:
                print(f"font {base}: {e}", file=sys.stderr)
                cache[xref] = None
        out[key] = cache[xref]
    return out


def items(doc, page, cache):
    fs = fonts(doc, page.number, cache)
    out = []
    for sid, span in enumerate(page.get_texttrace()):
        f = fs.get(span["font"])
        size = span["size"]
        dx, dy = span["dir"]
        for ucs, gid, (ox, oy), bbox in span["chars"]:
            name = f.names[gid] if f and 0 <= gid < len(f.names) else f"gid{gid}"
            box = f.boxes.get(name) if f else None
            if f and box is None:
                continue  # Glyph without outline, such as a space
            if box is not None and abs(dx - 1) < 1e-6 and abs(dy) < 1e-6:
                x0, y0, x1, y1 = box
                r = pymupdf.Rect(ox + x0 * size, oy - y1 * size, ox + x1 * size, oy - y0 * size)
            else:
                r = pymupdf.Rect(bbox)
            if r.is_empty:
                continue
            out.append((r, name, span["font"], sid, (f, name, ox, oy, size) if box is not None else None))
    return out


class Outline(BasePen):
    """Segments of a glyph outline in page coordinates"""

    def __init__(self, f, ox, oy, size):
        super().__init__(None)
        self.k, self.ox, self.oy, self.segs = f.scale * size, ox, oy, []

    def p(self, pt):
        return pymupdf.Point(self.ox + pt[0] * self.k, self.oy - pt[1] * self.k)

    def _moveTo(self, pt):
        self.start = self.cur = self.p(pt)

    def _lineTo(self, pt):
        q = self.p(pt)
        self.segs.append(("l", self.cur, q))
        self.cur = q

    def _curveToOne(self, a, b, c):
        a, b, c = self.p(a), self.p(b), self.p(c)
        self.segs.append(("c", self.cur, a, b, c))
        self.cur = c

    def _closePath(self):
        if abs(self.cur - self.start) > 1e-9:
            self.segs.append(("l", self.cur, self.start))
        self.cur = self.start


def mask(glyph, clip):
    """Pixels of the filled outline of a glyph within the rectangle clip"""
    f, name, ox, oy, size = glyph
    pen = Outline(f, ox, oy, size)
    f.draw(name, pen)
    doc = pymupdf.open()
    page = doc.new_page(width=clip.width, height=clip.height)
    sh = page.new_shape()
    shift = pymupdf.Point(clip.x0, clip.y0)
    for s in pen.segs:
        if s[0] == "l":
            sh.draw_line(s[1] - shift, s[2] - shift)
        else:
            sh.draw_bezier(s[1] - shift, s[2] - shift, s[3] - shift, s[4] - shift)
    sh.finish(color=None, fill=(0, 0, 0), closePath=False, even_odd=False)
    sh.commit()
    pix = page.get_pixmap(matrix=pymupdf.Matrix(1 / RES, 1 / RES), colorspace=pymupdf.csGRAY)
    return pix.samples


def ink(a, b):
    """Area in square points where the filled outlines of two glyphs overlap"""
    if a[4] is None or b[4] is None:
        return None
    clip = (a[0] & b[0])
    ma, mb = mask(a[4], clip), mask(b[4], clip)
    return sum(1 for x, y in zip(ma, mb) if x < 128 and y < 128) * RES * RES


def own_flag(a, b):
    """Whether the glyphs are a note head and a flag of the same stem"""
    heads = [x[0] for x in (a, b) if x[1].startswith("noteheads.")]
    flags = [x[0] for x in (a, b) if x[1].startswith("flags.")]
    if not heads or not flags:
        return False
    h, fl = heads[0], flags[0]
    return min(abs(h.x0 - fl.x0), abs(h.x1 - fl.x0), abs(h.x1 - fl.x1), abs(h.x0 - fl.x1)) < 2


def check(name, doc, cache):
    found = 0
    for n, page in enumerate(doc, 1):
        st = staves(page)
        if len(st) < 2:
            continue
        gs = systems(page, st)
        sysof = {k: i for i, g in enumerate(gs) for k in g}
        owner = [[] for _ in st]
        for it in items(doc, page, cache):
            r = it[0]
            # Glyphs in the staff band of two staves
            bands = [k for k, (top, bot, d, x0) in enumerate(st) if r.y0 < bot - 0.1 and r.y1 > top + 0.1]
            if len(bands) > 1:
                continue
            cy = (r.y0 + r.y1) / 2
            k = min(range(len(st)), key=lambda k: 0 if st[k][0] <= cy <= st[k][1] else min(abs(cy - st[k][0]), abs(cy - st[k][1])))
            owner[k].append(it)
        for k in range(len(st) - 1):
            kind = "within system" if sysof[k] == sysof[k + 1] else "between systems"
            # Only what reaches below the upper staff and above the lower one
            up = [x for x in owner[k] if x[0].y1 > st[k][1]]
            lo = [x for x in owner[k + 1] if x[0].y0 < st[k + 1][0]]
            for a in up:
                for b in lo:
                    ra, rb = a[0], b[0]
                    if rb.x0 >= ra.x1 or rb.x1 <= ra.x0 or rb.y0 >= ra.y1:
                        continue
                    ov = ra & rb
                    if ov.width > TOL and ov.height > TOL and a[3] != b[3] and not own_flag(a, b):
                        area = ink(a, b)
                        found += 1 if area is None or area > 0 else 0
                        print(f"{name}: p{n} staves {k + 1}/{k + 2} ({kind}): {a[1]} {a[2]} {tuple(round(v, 1) for v in ra)} x {b[1]} {b[2]} {tuple(round(v, 1) for v in rb)}: ink {'?' if area is None else f'{area:.3f}'}")
    return found


if __name__ == "__main__":
    total = 0
    for arg in sys.argv[1:]:
        if arg.endswith(".zip"):
            with zipfile.ZipFile(arg) as z:
                for m in sorted(z.namelist()):
                    if m.endswith(".pdf"):
                        total += check(f"{arg.split('/')[-1]}:{m}", pymupdf.open(stream=z.read(m), filetype="pdf"), {})
        else:
            total += check(arg.split("/")[-1], pymupdf.open(arg), {})
    print(f"pairs whose ink overlaps: {total}")
