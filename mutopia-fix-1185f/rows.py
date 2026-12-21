# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Usage: rows.py [--rotated] TSV...  -- contacts without the artifacts of real.py:
# PDF basename, page, category, area, names, refs
import sys, re
rot = sys.argv[1] == "--rotated"
paths = sys.argv[2:] if rot else sys.argv[1:]
def artifact(pdf, cat, names):
    if "brackettips" in names: return True
    if cat == "CxVbar": return True
    if cat == "glyph:TxT": return True
    if rot and cat in ("GheadxB", "GflagxB"): return True
    if "Phaeton" in pdf and cat == "GotherxH" and re.search(r"clefs|accidentals", names): return True
    return False
for path in paths:
    for line in open(path):
        c = line.rstrip("\n").split("\t")
        names = re.sub(r"\((Emmentaler|TeXGyre)[^)]*\)", "", c[5])
        if artifact(c[0], c[2], names): continue
        refs = " ".join(re.sub(r"^.*/", "", r) for r in (c[6].split() if len(c) > 6 else []))
        print("\t".join([c[0].split("/")[-2] + "/" + c[0].split("/")[-1], c[1], c[2], c[3], names, refs]))
