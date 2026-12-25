# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

import csv, sys, os, re, collections
def rd(p):
    with open(p) as f: return list(csv.DictReader(f, delimiter="\t"))
def short(key):
    return re.sub(r"^.*-(a4|let)-pdfs\.zip/", lambda m: ("A4 " if m.group(1)=="a4" else "L "), key).replace(".pdf","")
d=sys.argv[1]; thr=float(sys.argv[2]) if len(sys.argv)>2 else 0.3
x1={}
for r in rd(os.path.join(d,"staves.tsv")):
    k=(r["key"],r["page"]); x1[k]=max(x1.get(k,0),float(r["x1"]))
n=0
for r in rd(os.path.join(d,"pages.tsv")):
    k=(r["key"],r["page"])
    if k in x1:
        o=float(r["ink_x1"])-x1[k]
        if o>thr:
            n+=1; print(short(r["key"]), r["page"], f"{o:.2f}")
print("pages",n)
