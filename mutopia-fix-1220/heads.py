# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: heads.py PIECEDIR_A REPORTDIR_A PIECEDIR_B REPORTDIR_B
#
# Compares the note heads of two engravings of a piece, file by file:
# each note head, a glyph of the music font, is taken with the source
# location of its point-and-click link, its page, its system (from
# systems.tsv of the report), and its left edge.  The heads of one source
# location are paired in order of page, system, and position.  For each
# file it prints the heads that change page or system and those whose
# left edge moves by more than 0.01 pt, with the largest move.
import sys
import os
import csv
import collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pymupdf
import geom
import measure

TOL = 0.01


def systems(reportdir):
    out = collections.defaultdict(list)
    with open(os.path.join(reportdir, "systems.tsv"), newline="") as f:
        for r in csv.DictReader(f, delimiter="\t"):
            out[(r["key"], int(r["page"]))].append((int(r["system"]), float(r["top"]), float(r["bottom"])))
    return out


def system_of(y, rows):
    if not rows:
        return -1
    return min(rows, key=lambda s: 0 if s[1] <= y <= s[2] else min(abs(y - s[1]), abs(y - s[2])))[0]


def link_of(b, links):
    """Source of the link whose box overlaps the box b the most, as a
    share of the union of the two."""
    best = None
    for r, src in links:
        w = min(b[2], r[2]) - max(b[0], r[0])
        h = min(b[3], r[3]) - max(b[1], r[1])
        if w <= 0 or h <= 0:
            continue
        union = (b[2] - b[0]) * (b[3] - b[1]) + (r[2] - r[0]) * (r[3] - r[1]) - w * h
        iou = w * h / union
        if best is None or iou > best[0]:
            best = (iou, src)
    return best[1] if best else "-"


def heads(piecedir, reportdir):
    syst = systems(reportdir)
    out = {}
    for key, data in measure.members(piecedir):
        if not key.endswith(".pdf"):
            continue
        doc = pymupdf.open(stream=data, filetype="pdf")
        fc = geom.FontCache(doc)
        rows = []
        for page in doc:
            fonts = fc.page_fonts(page.number)
            links = measure.page_links(page)
            for span in page.get_texttrace():
                f = fonts.get(span["font"])
                if f is None:
                    continue
                for ucs, gid, origin, bbox in span["chars"]:
                    name = f.names[gid] if 0 <= gid < len(f.names) else ""
                    if geom.glyph_class(span["font"], name) != "head":
                        continue
                    cy = (bbox[1] + bbox[3]) / 2
                    rows.append((link_of(bbox, links), page.number + 1,
                                 system_of(cy, syst.get((key, page.number + 1), [])), bbox[0]))
        out[key] = (len(doc), rows)
    return out


def main():
    a = heads(sys.argv[1], sys.argv[2])
    b = heads(sys.argv[3], sys.argv[4])
    same = True
    for key in sorted(set(a) | set(b)):
        if key not in a or key not in b:
            print(f"{key}: only in {'A' if key in a else 'B'}")
            same = False
            continue
        (pa, ra), (pb, rb) = a[key], b[key]
        # Breaks: the systems of each source location
        sa, sb = collections.defaultdict(set), collections.defaultdict(set)
        for src, p, s, x in ra:
            sa[src].add((p, s))
        for src, p, s, x in rb:
            sb[src].add((p, s))
        moved = sorted(src for src in set(sa) | set(sb) if sa.get(src) != sb.get(src))
        # Positions: the left edges of the heads of each system, in order
        xa, xb = collections.defaultdict(list), collections.defaultdict(list)
        for src, p, s, x in ra:
            xa[(p, s)].append(x)
        for src, p, s, x in rb:
            xb[(p, s)].append(x)
        counts = sorted(k for k in set(xa) | set(xb) if len(xa.get(k, [])) != len(xb.get(k, [])))
        shifted, maxdx, where = 0, 0.0, []
        for k in sorted(set(xa) & set(xb)):
            if k in counts:
                continue
            n = sum(abs(u - v) > TOL for u, v in zip(sorted(xa[k]), sorted(xb[k])))
            if n:
                shifted += n
                maxdx = max([maxdx] + [abs(u - v) for u, v in zip(sorted(xa[k]), sorted(xb[k]))])
                where.append(f"p{k[0]}s{k[1]}")
        ok = pa == pb and not moved and not counts and not shifted
        same &= ok
        print(f"{key}: pages {pa}/{pb}, heads {len(ra)}/{len(rb)}, sources in other systems {len(moved)}, "
              f"systems with other head counts {len(counts)}, heads moved {shifted} (max {maxdx:.2f} pt): "
              + ("same" if ok else "DIFFERENT; " + " ".join(moved[:2]) + " " + " ".join(where[:8])))
    print("ALL SAME" if same else "SOME DIFFERENT")


if __name__ == "__main__":
    main()
