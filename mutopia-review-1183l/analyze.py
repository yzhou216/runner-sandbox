# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

import csv, sys, os, re, collections, math

def rd(p):
    with open(p) as f:
        return list(csv.DictReader(f, delimiter="\t"))

def short(key):
    k = re.sub(r"^.*-(a4|let)-pdfs\.zip/", lambda m: ("A4 " if m.group(1) == "a4" else "L ") , key)
    return k.replace(".pdf", "")

def main(d, mode):
    if mode == "compressed":
        pages = collections.defaultdict(set)
        for r in rd(os.path.join(d, "gaps.tsv")):
            g = float(r["gap_ss"])
            lim = 5 if r["kind"] == "staff" else 8
            if g < lim - 0.02:
                pages[short(r["key"])].add(int(r["page"]))
        tot = 0
        for k in sorted(pages):
            tot += len(pages[k])
            print(k, sorted(pages[k]))
        print("total", tot)
    elif mode == "overrun":
        mx = {}
        for r in rd(os.path.join(d, "staves.tsv")):
            o = float(r["ink_x1"]) - float(r["x1"])
            k = (short(r["key"]), int(r["page"]))
            if o > mx.get(k, (0,))[0]:
                mx[k] = (o, r["system"], r["staff"])
        n = 0
        for k in sorted(mx):
            if mx[k][0] > 0.3:
                n += 1
                print(k, f"{mx[k][0]:.2f}", "sys", mx[k][1], "staff", mx[k][2])
        print("pages", n)
    elif mode == "outside":
        for r in rd(os.path.join(d, "pages.tsv")):
            if r["outside"] == "1":
                print(short(r["key"]), r["page"], r["ink_x0"], r["ink_y0"], r["ink_x1"], r["ink_y1"], r["width"], r["height"])
    elif mode == "contacts":
        rows = [r for r in rd(os.path.join(d, "contacts.tsv")) if float(r["dist"]) == 0 or float(r["area"]) > 0]
        c = collections.Counter((r["clsA"], r["clsB"]) for r in rows)
        for k, v in c.most_common():
            print(v, *k)
        print("total", len(rows))
        near = [r for r in rd(os.path.join(d, "contacts.tsv")) if 0 < float(r["dist"]) < 0.01 and float(r["area"]) == 0]
        print("near misses <0.01:", len(near))
        for r in near:
            print("  near", short(r["key"]), r["page"], r["clsA"], r["nameA"], r["clsB"], r["nameB"], r["dist"], r["x0"], r["y0"])

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
