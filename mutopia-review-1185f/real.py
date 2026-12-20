# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Contacts of the scan that are not artifacts, per PDF and source line
import sys, re, collections
LANDSCAPE = ("BWV549prelude", "bwv599", "Lobt", "ChristlagMut", "Ich_ruf_zu_dir2", "Womut", "BuxWv185", "Mendelssohn_op65_6")
def artifact(pdf, cat, names, rotated):
    if "brackettips" in names: return True
    if cat == "CxVbar": return True                       # slur or tie across a bar line
    if cat == "glyph:TxT": return True                    # kerning within text
    if rotated and cat in ("GheadxB", "GflagxB"): return True   # stems after rotation
    if "Phaeton" in pdf and cat == "GotherxH" and re.search(r"clefs|accidentals", names): return True  # incipit staves
    return False
rows = collections.defaultdict(list)
for path in sys.argv[1:]:
    rotated = "rot" in path
    for line in open(path):
        c = line.rstrip("\n").split("\t")
        pdf = c[0].split("/")[-1]
        if not rotated and any(pdf.startswith(x) for x in LANDSCAPE): continue
        names = re.sub(r"\((Emmentaler|TeXGyre)[^)]*\)", "", c[5])
        if artifact(c[0], c[2], names, rotated): continue
        rows[pdf].append((c[1], c[2], float(c[3]), names, c[6] if len(c) > 6 else ""))
for pdf in sorted(rows):
    rs = rows[pdf]
    cats = collections.Counter(r[1] + " " + r[3] for r in rs)
    print(f"== {pdf}: {len(rs)}")
    for k, v in cats.most_common(12): print(f"   {v:5d} {k}")
