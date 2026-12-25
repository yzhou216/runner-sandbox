# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
import sys, hashlib, difflib
import pymupdf
D = sys.argv[1]
a = pymupdf.open(f"{D}/pdf-D9-DS/x/out/D9-DS/plain/letter/DavidEtJonathas.pdf"); b = pymupdf.open(f"{D}/pdf-D10-DS/x/out/D10-DS/plain/letter/DavidEtJonathas.pdf")
def dsig(pg):
    return hashlib.md5(repr([(str(d["items"]), d.get("fill"), d.get("color")) for d in pg.get_drawings()]).encode()).hexdigest()
for i in range(len(a)):
    ta, tb = a[i].get_text(), b[i].get_text()
    da, db = dsig(a[i]), dsig(b[i])
    if ta != tb or da != db:
        print("letter page", i + 1, "text differs" if ta != tb else "", "drawings differ" if da != db else "")
        if i + 1 == 90:
            print("\n".join(list(difflib.unified_diff(ta.splitlines(), tb.splitlines(), lineterm=""))[:20]))
for paper, part, pages in (("a4", "basse", [14]), ("a4", "taille", [9, 11, 13]), ("letter", "basse", [15]), ("letter", "taille", [10, 13])):
    d = pymupdf.open(f"{D}/pdf-D11-DP/x/out/D11-DP/plain/{paper}/DavidEtJonathas-{part}.pdf")
    for p in pages:
        t = d[p - 1].get_text()
        print(paper, part, p, " | ".join(l for l in t.splitlines() if len(l) > 3 and not l.isdigit())[:400])
