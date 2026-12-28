# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: annot.py REPORT PIECEDIR
#
# Reads REPORT/contacts.tsv, REPORT/links.tsv, and REPORT/staves.tsv of
# measure.py and links.py and writes:
#   REPORT/contacts_src.tsv  each contact with the source location (file,
#                            line, column) of the nearest point-and-click
#                            link on its page and the distance to it
#   REPORT/pagelines.tsv     for each page and source file, the lowest and
#                            highest line of its links
#   REPORT/centres.tsv       distances between the centre lines of
#                            consecutive staves of each page, in staff
#                            spaces, marked staff (within a system) or
#                            system (between systems)
#   REPORT/barnums.tsv       digit-only words in the left fifth of each
#                            page, such as bar numbers at system starts
import csv
import io
import math
import os
import re
import sys
import zipfile
import collections
import pymupdf


def read(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return list(csv.DictReader(f, delimiter="\t"))


def short(uri):
    m = re.match(r"textedit://(.*):(\d+):(\d+)(?::\d+)?$", uri)
    if not m:
        return uri, 0, 0
    path = m.group(1)
    path = re.sub(r"^.*?/(ftp|converted)/", "", path)
    path = re.sub(r"^.*?-lys/", "", path)
    return os.path.basename(path) if "/" not in path else path, int(m.group(2)), int(m.group(3))


def pdfs(piecedir):
    for f in sorted(os.listdir(piecedir)):
        p = os.path.join(piecedir, f)
        if f.endswith(".pdf"):
            yield f, open(p, "rb").read()
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in sorted(z.namelist()):
                    if m.endswith(".pdf"):
                        yield f"{f}/{m}", z.read(m)


def main():
    rep, piecedir = sys.argv[1], sys.argv[2]
    links = collections.defaultdict(list)
    for r in read(os.path.join(rep, "links.tsv")):
        f, ln, col = short(r["uri"])
        links[(r["key"], r["page"])].append((float(r["x0"]), float(r["y0"]), float(r["x1"]), float(r["y1"]), f, ln, col))
    with open(os.path.join(rep, "contacts_src.tsv"), "w") as out:
        rows = read(os.path.join(rep, "contacts.tsv"))
        cols = list(rows[0].keys()) if rows else []
        print(*cols, "src", "srcdist", sep="\t", file=out)
        for r in rows:
            cx = (float(r["x0"]) + float(r["x1"])) / 2
            cy = (float(r["y0"]) + float(r["y1"])) / 2
            best = None
            for x0, y0, x1, y1, f, ln, col in links[(r["key"], r["page"])]:
                d = math.hypot(max(x0 - cx, 0, cx - x1), max(y0 - cy, 0, cy - y1))
                if best is None or d < best[0]:
                    best = (d, f"{f}:{ln}:{col}")
            print(*(r[c] for c in cols), best[1] if best else "", f"{best[0]:.1f}" if best else "", sep="\t", file=out)
    with open(os.path.join(rep, "pagelines.tsv"), "w") as out:
        print("key\tpage\tfile\tminline\tmaxline\tlinks", file=out)
        for (key, page), ls in sorted(links.items(), key=lambda kv: (kv[0][0], int(kv[0][1]))):
            byf = collections.defaultdict(list)
            for *_, f, ln, col in ls:
                byf[f].append(ln)
            for f, lns in sorted(byf.items()):
                print(key, page, f, min(lns), max(lns), len(lns), sep="\t", file=out)
    with open(os.path.join(rep, "centres.tsv"), "w") as out:
        print("key\tpage\tsystem\tkind\tindex\tcentre_ss\tss", file=out)
        st = collections.defaultdict(list)
        for r in read(os.path.join(rep, "staves.tsv")):
            st[(r["key"], int(r["page"]))].append(r)
        for (key, page), rs in sorted(st.items()):
            prev = None
            for r in rs:
                c = (float(r["top"]) + float(r["bottom"])) / 2
                ss = float(r["ss"])
                if prev is not None:
                    kind = "staff" if prev["system"] == r["system"] else "system"
                    pc = (float(prev["top"]) + float(prev["bottom"])) / 2
                    print(key, page, r["system"], kind, r["staff"], f"{(c - pc) / float(prev['ss']):.3f}", f"{ss:.3f}", sep="\t", file=out)
                prev = r
    with open(os.path.join(rep, "barnums.tsv"), "w") as out:
        print("key\tpage\tx0\ty0\tx1\ty1\ttext", file=out)
        for key, data in pdfs(piecedir):
            doc = pymupdf.open(stream=data, filetype="pdf")
            for page in doc:
                W = page.rect.width
                for w in page.get_text("words"):
                    if re.fullmatch(r"\d+", w[4]) and w[0] < 0.2 * W:
                        print(key, page.number + 1, *(f"{v:.2f}" for v in w[:4]), w[4], sep="\t", file=out)
            doc.close()


if __name__ == "__main__":
    main()
