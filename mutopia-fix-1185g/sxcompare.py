# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Compares two builds of the same pieces by the Makefile of MutopiaProject,
# each a directory with build/logs and dist/ftp: for each piece, the number
# of log lines with each message below, then for each PDF its pages, how
# many of them render the same at 36 dpi, and how many hold the same text,
# and for each MIDI file whether its bytes are the same.
# Usage: sxcompare.py HEAD VARIANT PIECE...
import hashlib, pathlib, sys, zipfile
import pymupdf

MESSAGES = {
    "page-turnable": "found a page-turnable place which was not breakable",
    "loose column": "Loose column does not have right side to attach to",
    "over-full": "compressing over-full page",
    "programming error": "programming error",
    "warning": "warning",
}


def counts(root, piece):
    lines = (root / "build/logs" / f"{piece}.log").read_text(errors="replace").splitlines()
    return {k: sum(v in line for line in lines) for k, v in MESSAGES.items()}


def files(root, piece, kind):
    out = {}
    d = root / "dist/ftp" / piece
    for z in sorted(d.glob(f"*-{kind}s.zip")):
        with zipfile.ZipFile(z) as zf:
            for name in zf.namelist():
                key = f"{z.name}/{name}" if kind == "pdf" else name
                out[key] = zf.read(name)
    for f in sorted(d.glob(f"*.{'pdf' if kind == 'pdf' else 'mid'}")):
        out[f.name] = f.read_bytes()
    return out


def pages(data):
    doc = pymupdf.open(stream=data, filetype="pdf")
    return [hashlib.md5(p.get_pixmap(dpi=36, colorspace=pymupdf.csGRAY).samples).hexdigest()
            for p in doc]


def texts(data):
    return [p.get_text() for p in pymupdf.open(stream=data, filetype="pdf")]


status = 0
head, variant = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
for piece in sys.argv[3:]:
    print(f"== {piece}")
    a, b = counts(head, piece), counts(variant, piece)
    for k in MESSAGES:
        print(f"  {k}: {a[k]} at the head, {b[k]} in the variant")
    pa, pb = files(head, piece, "pdf"), files(variant, piece, "pdf")
    for name in sorted(set(pa) | set(pb)):
        if name not in pa or name not in pb:
            print(f"  {name}: only in the {'variant' if name in pb else 'head'}")
            status = 1
            continue
        ha, hb = pages(pa[name]), pages(pb[name])
        same = sum(x == y for x, y in zip(ha, hb))
        first = [i + 1 for i, (x, y) in enumerate(zip(ha, hb)) if x != y][:8]
        text = sum(x == y for x, y in zip(texts(pa[name]), texts(pb[name])))
        print(f"  {name}: {len(ha)} pages at the head, {len(hb)} in the variant,"
              f" {same} the same, {text} with the same text"
              + (f"; first different pages {first}" if first else ""))
    ma, mb = files(head, piece, "mid"), files(variant, piece, "mid")
    names = sorted(set(ma) | set(mb))
    same = [n for n in names if ma.get(n) is not None and ma.get(n) == mb.get(n)]
    print(f"  MIDI: {len(same)} of {len(names)} files the same byte for byte")
    for n in names:
        if n not in same:
            print(f"  MIDI different: {n}")
sys.exit(status)
