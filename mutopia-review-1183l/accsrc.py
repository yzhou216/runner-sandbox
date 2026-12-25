# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

import csv,sys,re,math,collections
d=sys.argv[1]
rows=[r for r in csv.DictReader(open(d+"/contacts.tsv"),delimiter="\t") if (float(r["dist"])==0 or float(r["area"])>0) and "acc" in (r["clsA"],r["clsB"])]
links=collections.defaultdict(list)
for l in csv.DictReader(open(d+"/links.tsv"),delimiter="\t"):
    if "/ly/" in l["uri"] and "/nix/store" not in l["uri"]:
        links[(l["key"],l["page"])].append((float(l["x0"]),float(l["y0"]),float(l["x1"]),float(l["y1"]),re.sub(r"^.*/ly/[^/]+/[^/]+/","",l["uri"])))
def short(key): return re.sub(r"^.*-(a4|let)-pdfs\.zip/",lambda m:("A4 " if m.group(1)=="a4" else "L "),key).replace(".pdf","")
c=collections.Counter()
for r in rows:
    a,b=("A","B") if r["clsA"]=="acc" else ("B","A")
    bb=[float(v) for v in r["bbox"+a].split(",")]
    ax1=bb[2]; ay=(bb[1]+bb[3])/2
    # note head to the right of the accidental: nearest link whose x0 >= accidental right - 0.5 and vertically within 2pt
    cand=[t for t in links[(r["key"],r["page"])] if t[0]>=ax1-0.6 and t[0]-ax1<9 and abs((t[1]+t[3])/2-ay)<4]
    cand.sort(key=lambda t:(t[0]-ax1))
    u=cand[0][4] if cand else "?"
    c[(u,r["name"+a],r["cls"+b],short(r["key"]),r["page"],r["area"],r["dist"])]+=1
for k,v in sorted(c.items()): print(*k,v)
