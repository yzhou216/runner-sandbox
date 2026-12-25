# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

import csv,sys,collections,re
SKIP={("brtip","stem"),("diag","staff"),("diag","stem"),("beam","dyn"),("dyn","stem"),("diag","ledger"),("diag","fing")}
def short(key): return re.sub(r"^.*-(a4|let)-pdfs\.zip/",lambda m:("A4 " if m.group(1)=="a4" else "L "),key).replace(".pdf","")
def load(d):
    c=collections.Counter(); byfile=collections.Counter()
    for r in csv.DictReader(open(d+"/contacts.tsv"),delimiter="\t"):
        if (r["clsA"],r["clsB"]) in SKIP: continue
        if float(r["dist"])==0 or float(r["area"])>0:
            c[(r["clsA"],r["clsB"])]+=1; byfile[(short(r["key"]),r["clsA"],r["clsB"])]+=1
    pages=collections.Counter()
    for r in csv.DictReader(open(d+"/pages.tsv"),delimiter="\t"): pages[short(r["key"])]=max(pages[short(r["key"])],int(r["page"]))
    comp=collections.Counter()
    for r in csv.DictReader(open(d+"/gaps.tsv"),delimiter="\t"):
        if float(r["gap_ss"])< (5 if r["kind"]=="staff" else 8)-0.02: comp[(short(r["key"]),r["page"])]=1
    cf=collections.Counter(k[0] for k in comp)
    md5={(short(r["key"]),r["page"]):r["render_md5"] for r in csv.DictReader(open(d+"/pages.tsv"),delimiter="\t")}
    return c,byfile,pages,cf,md5
h,v=load(sys.argv[1]),load(sys.argv[2])
print("class diffs:",{k:(h[0][k],v[0][k]) for k in set(h[0])|set(v[0]) if h[0][k]!=v[0][k]})
print("file-class diffs:",{k:(h[1][k],v[1][k]) for k in sorted(set(h[1])|set(v[1])) if h[1][k]!=v[1][k]})
print("page count diffs:",{k:(h[2][k],v[2][k]) for k in set(h[2])|set(v[2]) if h[2][k]!=v[2][k]})
print("compressed diffs:",{k:(h[3][k],v[3][k]) for k in set(h[3])|set(v[3]) if h[3][k]!=v[3][k]})
ch=sorted({k[0] for k in set(h[4])|set(v[4]) if h[4].get(k)!=v[4].get(k)})
print("files with changed renders:",ch)
