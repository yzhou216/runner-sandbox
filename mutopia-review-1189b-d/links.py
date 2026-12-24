# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: links.py PIECEDIR LINKSDIR REPORTDIR
#
# Classifies the contacts of REPORTDIR/contacts.tsv (measure.py) with the
# point-and-click links of the PDFs of PIECEDIR and the records that
# links.ily writes to LINKSDIR.  Each curve becomes Tie, Slur,
# PhrasingSlur, or curve when no link matches it, and each contact gets
# the bar of the notes between the bar lines around it.  Writes
# REPORTDIR/classified.tsv with the columns of contacts.tsv and kindA,
# kindB, system, and bar.
import sys
import os
import io
import csv
import glob
import zipfile
import collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geom

CURVES = {"Tie", "Slur", "PhrasingSlur", "LaissezVibrerTie", "RepeatTie"}


def pdfs(piecedir):
    out = {}
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if f.endswith(".pdf"):
            out[f] = open(p, "rb").read()
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in sorted(z.namelist()):
                    if m.endswith(".pdf"):
                        out[f"{f}/{m}"] = z.read(m)
    return out


def records(linksdir):
    """(basename, line, char) -> {name: set of bars}"""
    rec = collections.defaultdict(lambda: collections.defaultdict(set))
    for p in glob.glob(os.path.join(linksdir, "links-*.tsv")):
        for row in csv.reader(open(p, errors="replace"), delimiter="\t"):
            if len(row) < 6:
                continue
            name, path, line, char, _col, bar = row[:6]
            rec[(os.path.basename(path), line, char)][name].add(bar)
    return rec


def page_links(page, rec):
    out = []
    for l in page.get_links():
        uri = l.get("uri") or ""
        if not uri.startswith("textedit://"):
            continue
        path, line, char, _col = uri[len("textedit://"):].rsplit(":", 3)
        r = rec.get((os.path.basename(path), line, char), {})
        out.append((pymupdf.Rect(l["from"]), r, f"{os.path.basename(path)}:{line}:{char}"))
    return out


def iou(a, b):
    i = a & b
    if i.is_empty:
        return 0.0
    ia = i.width * i.height
    return ia / (a.width * a.height + b.width * b.height - ia + 1e-9)


def curve_kind(bbox, links):
    best, kind = 0.0, "curve"
    for rect, r in links:
        names = [n for n in r if n in CURVES]
        if not names:
            continue
        v = iou(bbox, rect)
        if v > best:
            best, kind = v, names[0]
    if kind in ("LaissezVibrerTie", "RepeatTie"):
        kind = "Tie"
    return kind if best > 0.5 else "curve"


def bands(page_sys):
    """Vertical band of each system, from the middle of the gap above it
    to the middle of the gap below it."""
    out = []
    for i, sy in enumerate(page_sys):
        top = -1e9 if i == 0 else (page_sys[i - 1][-1]["bottom"] + sy[0]["top"]) / 2
        bot = 1e9 if i == len(page_sys) - 1 else (sy[-1]["bottom"] + page_sys[i + 1][0]["top"]) / 2
        out.append((top, bot))
    return out


def bar_of(x, y, page_sys, bars, notes):
    """Bar of the notes between the bar lines around x in the system at y."""
    bs_ = bands(page_sys)
    si = next((i for i, (t, b) in enumerate(bs_) if t <= y < b), None)
    if si is None:
        return "", ""
    sy = page_sys[si]
    top, bot = bs_[si]
    xs = sorted(b.x0 / 2 + b.x1 / 2 for b in bars if b.y1 >= sy[0]["top"] - 1 and b.y0 <= sy[-1]["bottom"] + 1)
    left = max([v for v in xs if v <= x], default=-1e9)
    right = min([v for v in xs if v > x], default=1e9)
    unique = collections.Counter()
    shared = set()
    for rect, r in notes:
        cx, cy = (rect.x0 + rect.x1) / 2, (rect.y0 + rect.y1) / 2
        if left < cx < right and top <= cy < bot:
            bs = r.get("NoteHead", set())
            if len(bs) == 1:
                unique[next(iter(bs))] += 1
            shared |= bs
    if unique:
        return si, unique.most_common(1)[0][0]
    if shared:
        return si, "/".join(sorted(shared, key=lambda b: int(b) if b.lstrip("-").isdigit() else 0))
    return si, ""


def main():
    piecedir, linksdir, rep = sys.argv[1:4]
    rec = records(linksdir)
    rows = list(csv.DictReader(open(os.path.join(rep, "contacts.tsv")), delimiter="\t"))
    data = pdfs(piecedir)
    docs, cache = {}, {}
    out = open(os.path.join(rep, "classified.tsv"), "w")
    cols = list(rows[0].keys()) if rows else []
    print("\t".join(cols + ["kindA", "kindB", "system", "bar", "near"]), file=out)
    for r in rows:
        key, pno = r["key"], int(r["page"])
        if key not in docs:
            docs[key] = pymupdf.open(stream=data[key], filetype="pdf") if key in data else None
        doc = docs[key]
        if doc is None:
            continue
        if (key, pno) not in cache:
            page = doc[pno - 1]
            fonts = geom.FontCache(doc)
            objs, staves, ss, _ = geom.page_objects(doc, page, fonts.page_fonts(page.number))
            links = page_links(page, rec)
            cache[(key, pno)] = (
                geom.systems(staves, objs),
                [pymupdf.Rect(o["geom"].bounds) for o in objs if o["cls"] == "bar"],
                [(rect, r2) for rect, r2, _o in links if "NoteHead" in r2],
                [(rect, r2) for rect, r2, _o in links if any(n in CURVES for n in r2)],
                [(rect, o) for rect, r2, o in links if "NoteHead" in r2],
            )
        page_sys, bars, notes, curves, heads = cache[(key, pno)]
        kinds = []
        for c in ("A", "B"):
            if r[f"cls{c}"] == "curve":
                kinds.append(curve_kind(pymupdf.Rect(*map(float, r[f"bbox{c}"].split(","))), curves))
            else:
                kinds.append(r[f"cls{c}"])
        # Bar of the object that is not a bar line, or of the contact
        other = r["bboxB"] if r["clsA"] == "bar" else r["bboxA"] if r["clsB"] == "bar" else None
        if other:
            b = list(map(float, other.split(",")))
            x, y = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
        else:
            x, y = (float(r["x0"]) + float(r["x1"])) / 2, (float(r["y0"]) + float(r["y1"])) / 2
        si, bar = bar_of(x, y, page_sys, bars, notes)
        # Source location of the note head nearest to the contact
        cx, cy = (float(r["x0"]) + float(r["x1"])) / 2, (float(r["y0"]) + float(r["y1"])) / 2
        near = min(heads, key=lambda h: (max(h[0].x0 - cx, 0, cx - h[0].x1) ** 2 + max(h[0].y0 - cy, 0, cy - h[0].y1) ** 2),
                   default=(None, ""))[1]
        print("\t".join([r[k] for k in cols] + kinds + [str(si), bar, near]), file=out)
    out.close()


if __name__ == "__main__":
    main()
