# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: render.py PDF PAGE PGX PGY PCX PCY HALF OUTDIR
#
# Renders the window around the segment between the nearest points of a
# glyph (PGX, PGY, on its outline) and a stroked curve (PCX, PCY, on its
# path, whose stroke is HALF wide on each side), as exact.py gives them,
# with MuPDF (antialiasing off and on), Poppler's pdftoppm (off and on),
# and Ghostscript (off and on, at the lower zoom only, since it refuses
# higher resolutions), and finds along the segment where each
# renderer's ink of the curve ends and that of the glyph begins.  For
# pdftoppm and Ghostscript the page is cropped to the window first, so
# that the device coordinates stay small.
import sys
import os
import math
import subprocess
import numpy as np
import pymupdf
from PIL import Image
from scipy import ndimage


def analyse(P, label, a, wx0, wy0, zoom, pink, pg, u, seglen):
    ink = a < 128
    n = 20001
    ts = np.linspace(-6 / zoom, seglen + 6 / zoom, n)
    vals = []
    for t in ts:
        p = pink + u * t
        x, y = int(math.floor((p[0] - wx0) * zoom)), int(math.floor((p[1] - wy0) * zoom))
        vals.append(bool(ink[y, x]) if 0 <= x < a.shape[1] and 0 <= y < a.shape[0] else None)
    whites = [t for t, v in zip(ts, vals) if v is False]
    lab, nlab = ndimage.label(ink, structure=np.ones((3, 3)))
    if whites:
        lo, hi = min(whites), max(whites)
        P(f"{label}: image {a.shape[1]}x{a.shape[0]} px, ink fraction {ink.mean():.4f}, components {nlab}; white from t={lo:.6f} to t={hi:.6f} pt; "
          f"curve ink ends {lo:+.6f} pt from its geometric edge, glyph ink begins {seglen - hi:+.6f} pt before its geometric edge; "
          f"white gap {hi - lo:.6f} pt (geometric {seglen:.6f})")
    else:
        P(f"{label}: image {a.shape[1]}x{a.shape[0]} px, ink fraction {ink.mean():.4f}, components {nlab}; no white sample on the segment (geometric gap {seglen:.6f} pt)")


def main():
    pdf, pno = sys.argv[1], int(sys.argv[2])
    pgx, pgy, pcx, pcy, half = map(float, sys.argv[3:8])
    outdir = sys.argv[8]
    os.makedirs(outdir, exist_ok=True)
    pg, pc = np.array([pgx, pgy]), np.array([pcx, pcy])
    u = (pg - pc) / np.hypot(*(pg - pc))
    pink = pc + u * half
    mid = (pg + pink) / 2
    seglen = float(np.hypot(*(pg - pink)))
    tag = f"{os.path.basename(pdf)}-p{pno}"
    out = open(os.path.join(outdir, f"{tag}.txt"), "w")
    P = lambda *a: print(*a, file=out, flush=True)
    P(f"file {pdf} page {pno}: glyph point {pg}, curve point {pc}, half stroke {half}, geometric gap {seglen:.9f} pt")
    doc = pymupdf.open(pdf)
    page = doc[pno - 1]
    for zoom in (2000.0, 20000.0):
        rad = 0.5 * seglen + 20 / zoom
        clip = pymupdf.Rect(mid[0] - rad, mid[1] - rad, mid[0] + rad, mid[1] + rad)
        for aa in (0, 8):
            pymupdf.TOOLS.set_aa_level(aa)
            m = pymupdf.Matrix(zoom, 0, 0, zoom, -clip.x0 * zoom, -clip.y0 * zoom)
            pix = page.get_pixmap(matrix=m, clip=clip, colorspace=pymupdf.csGRAY, alpha=False)
            a = np.frombuffer(pix.samples, np.uint8).reshape(pix.height, pix.width)
            Image.fromarray(a).save(os.path.join(outdir, f"{tag}-{int(zoom)}-mupdf-aa{aa}.png"))
            analyse(P, f"zoom {zoom:g} MuPDF aa {aa}", a, clip.x0, clip.y0, zoom, pink, pg, u, seglen)
        pymupdf.TOOLS.set_aa_level(8)
        # One-page PDF cropped to the window; read the crop box back, since
        # the writer rounds it
        one = pymupdf.open()
        one.insert_pdf(doc, from_page=pno - 1, to_page=pno - 1)
        p1 = one[0]
        p1.set_cropbox(clip)
        crop_pdf = os.path.join(outdir, f"{tag}-{int(zoom)}-crop.pdf")
        one.save(crop_pdf)
        one.close()
        chk = pymupdf.open(crop_pdf)
        cb = chk[0].cropbox
        chk.close()
        P(f"zoom {zoom:g}: window {tuple(round(v, 7) for v in clip)}, crop box read back {tuple(round(v, 7) for v in cb)}")
        dpi = 72 * zoom
        for aa in ("no", "yes"):
            prefix = os.path.join(outdir, f"{tag}-{int(zoom)}-poppler-aa{aa}")
            r = subprocess.run(["pdftoppm", "-cropbox", "-r", f"{dpi:g}", "-gray", "-aa", aa, "-aaVector", aa, "-singlefile", "-png", crop_pdf, prefix],
                               capture_output=True, text=True)
            if r.returncode != 0 or not os.path.exists(prefix + ".png"):
                P(f"zoom {zoom:g} pdftoppm aa {aa}: failed {r.returncode} {r.stderr.strip()[:300]}")
                continue
            a = np.asarray(Image.open(prefix + ".png").convert("L"))
            analyse(P, f"zoom {zoom:g} pdftoppm aa {aa}", a, cb.x0, cb.y0, zoom, pink, pg, u, seglen)
        for bits in ((1, 4) if zoom <= 2000 else ()):
            png = os.path.join(outdir, f"{tag}-{int(zoom)}-gs-alpha{bits}.png")
            r = subprocess.run(["gs", "-q", "-dSAFER", "-dBATCH", "-dNOPAUSE", "-sDEVICE=pnggray", f"-r{dpi:g}",
                                f"-dGraphicsAlphaBits={bits}", f"-dTextAlphaBits={bits}", "-dUseCropBox",
                                f"-sOutputFile={png}", crop_pdf], capture_output=True, text=True)
            if r.returncode != 0 or not os.path.exists(png):
                P(f"zoom {zoom:g} gs alpha {bits}: failed {r.returncode} {(r.stderr or r.stdout).strip()[:300]}")
                continue
            a = np.asarray(Image.open(png).convert("L"))
            analyse(P, f"zoom {zoom:g} Ghostscript alpha bits {bits}", a, cb.x0, cb.y0, zoom, pink, pg, u, seglen)
    out.close()


if __name__ == "__main__":
    main()
