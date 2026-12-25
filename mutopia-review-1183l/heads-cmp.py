# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

import csv,sys,collections,re
def load(d,fkey,page):
    out=collections.defaultdict(list)
    for l in csv.DictReader(open(d+"/links.tsv"),delimiter="\t"):
        if not l["key"].endswith(fkey) or int(l["page"])!=page or "/ly/" not in l["uri"] or "/nix/store" in l["uri"]: continue
        w=float(l["x1"])-float(l["x0"]); h=float(l["y1"])-float(l["y0"])
        if not (abs(w-float(sys.argv[5]))<0.15 and abs(h-float(sys.argv[6]))<0.15): continue
        u=re.sub(r"^.*/ly/[^/]+/[^/]+/","",l["uri"]); f,ln=u.split(":")[:2]
        out[(f,ln)].append(float(l["x0"]))
    return out
fkey,page=sys.argv[3],int(sys.argv[4])
h,v=load(sys.argv[1],fkey,page),load(sys.argv[2],fkey,page)
mx=0; n=0; worst=None
for k in h:
    a=sorted(h[k]); b=sorted(v.get(k,[]))
    for x,y in zip(a,b):
        n+=1
        if abs(x-y)>mx: mx=abs(x-y); worst=k
print("heads",n,"max dx",round(mx,3),worst)
