# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: bars.py RAW.tsv PIECEDIR EV.txt
# For each collision row, the bar of each object: from the source of the
# object when it is a note or event of the EV dump, else from the nearest
# point-and-click link of a note head in the same staff band.
import sys, csv, re, io, zipfile, collections
import pymupdf
rows = list(csv.DictReader(open(sys.argv[1]), delimiter="\t"))
data = {}
import os
for f in sorted(os.listdir(sys.argv[2])):
    p = os.path.join(sys.argv[2], f)
    if f.endswith(".zip") and "pdfs" in f:
        with zipfile.ZipFile(p) as z:
            for m in z.namelist():
                data[f"{f}/{m}"] = z.read(m)
bar = {}
for line in open(sys.argv[3], errors="replace"):
    m = re.match(r"^EV (\S+) .*? (\S+:\d+:\d+) \((\S+)", line)
    if m:
        bar.setdefault(m.group(2), (m.group(1), m.group(3)))
LINK = re.compile(r"^textedit://(.*):(\d+):(\d+):(\d+)$")
docs = {}
def links(key, page):
    if key not in docs:
        docs[key] = pymupdf.open(stream=data[key], filetype="pdf")
    out = []
    for l in docs[key][page - 1].get_links():
        m = LINK.match(l.get("uri") or "")
        if m:
            name = os.path.basename(m.group(1))
            out.append((l["from"], f"{name}:{m.group(2)}:{m.group(3)}"))
    return out
def bb(s):
    return [float(v) for v in s.split(",")]
for r in rows:
    if r["clsA"] == "staff" and r["clsB"] == "text":
        d = bb(r["bboxB"]); ln = bb(r["bboxA"])
        cx = (d[0] + d[2]) / 2
        cands = []
        for rect, src in links(r["key"], int(r["page"])):
            b = bar.get(src)
            if not b or b[1] != "note-event":
                continue
            # Note heads of the same staff: within 3 staff spaces of the line
            cy = (rect.y0 + rect.y1) / 2
            if abs(cy - ln[1]) > 25:
                continue
            cands.append((abs((rect.x0 + rect.x1) / 2 - cx), src, b[0]))
        cands.sort()
        near = cands[0] if cands else (None, "-", "?")
        print(r["key"], r["page"], "tuplet", r["srcB"].split("/")[-1], "near", near[1], "bar", near[2], sep="\t")
    else:
        sa, sb = r["srcA"].split("/")[-1], r["srcB"].split("/")[-1]
        print(r["key"], r["page"], f"{r['clsA']}x{r['clsB']}", sa, bar.get(sa, ("?",))[0], sb, bar.get(sb, ("?",))[0], sep="\t")
