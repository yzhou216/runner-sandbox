# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Measure the gaps between the staves of LilyPond PDF files and compare
# them with the natural and minimum gaps of each piece.
#
# Usage: gaps-r8.py CONFIG ROOT
#
# CONFIG has lines "PIECE KIND=NAT/MIN ... [brace=NAMES,NAMES...]" with
# KIND staff (staves whose bar lines connect), group (staves of one system
# whose bar lines do not connect, and the staff below the last staff of a
# brace), system (systems of one score), and movement (the last system of
# a score and the first one of the next score, with no title between them,
# which score-system-spacing spaces), and NAT and MIN in staff spaces
# between the reference points (staff centres); a line "default ..." gives
# the values for pieces that are not listed.  brace lists the instrument
# names of the staves that a brace joins inside a staff group, each entry
# as NAME|NAME for the full and the short name of one staff, with "_" for
# a space.  ROOT is the
# dist/ftp directory of a build.  Each PDF file under ROOT, and each one in
# a -pdfs.zip, is measured.  The output has one line per page.
#
# A system whose staves start more than 1 pt right of the leftmost staff
# start of its file begins a score.  The gap above it is a title gap, which
# is reported and not compared, when text starts within 2 pt of that
# leftmost staff start between the two systems, as the piece header of
# scoreTitleMarkup does, and a movement gap otherwise.  Positions are
# compared unrounded.
import io
import re
import sys
import zipfile
from pathlib import Path

import pymupdf

STAFF_HEIGHT = 4  # staff spaces between the outer lines of a staff
TOLERANCE = 0.02  # pt


def load_config(path):
    conf = {}
    for line in Path(path).read_text().splitlines():
        line = line.split("#", 1)[0].split()
        if not line:
            continue
        kinds = {"brace": []}
        for item in line[1:]:
            kind, values = item.split("=")
            if kind == "brace":
                kinds["brace"] = [set(name.replace("_", " ") for name in entry.split("|"))
                                  for entry in values.split(",")]
                continue
            nat, mn = values.split("/")
            kinds[kind] = (float(nat), float(mn))
        conf[line[0]] = kinds
    return conf


def lines_of(page):
    hor, ver = [], []
    for d in page.get_drawings():
        width = d.get("width") or 0
        for item in d["items"]:
            if item[0] == "l":
                p, q = item[1], item[2]
                if abs(p.y - q.y) < 0.01 and abs(p.x - q.x) > 30:
                    hor.append((min(p.x, q.x), max(p.x, q.x), p.y, width))
                elif abs(p.x - q.x) < 0.01 and abs(p.y - q.y) > 1:
                    ver.append((p.x, min(p.y, q.y), max(p.y, q.y), width))
            elif item[0] == "re":
                r = item[1]
                if r.height < 1.2 and r.width > 30:
                    hor.append((r.x0, r.x1, (r.y0 + r.y1) / 2, r.height))
                elif r.width < 3.5 and r.height > 1:
                    ver.append(((r.x0 + r.x1) / 2, r.y0, r.y1, r.width))
    return hor, ver


def staves_of(hor):
    # Five equally spaced thin lines of the same horizontal extent, at
    # their unrounded positions
    by_extent = {}
    for x0, x1, y, w in hor:
        if w < 0.8:
            by_extent.setdefault((round(x0, 1), round(x1, 1)), []).append(y)
    staves = []
    for (x0, x1), found in by_extent.items():
        ys = []
        for y in sorted(found):
            if not ys or y - ys[-1] > 0.005:
                ys.append(y)
        i = 0
        while i + 4 < len(ys):
            d = [ys[i + k + 1] - ys[i + k] for k in range(4)]
            if max(d) - min(d) < 0.05 and 2.5 < d[0] < 7:
                staves.append({"top": ys[i], "bottom": ys[i + 4], "x0": x0, "x1": x1,
                               "ss": (ys[i + 4] - ys[i]) / STAFF_HEIGHT})
                i += 5
            else:
                i += 1
    return sorted(staves, key=lambda s: s["top"])


def kind_of(a, b, ver):
    # Staves of one system are joined by the system start bar at their
    # left end, and those of one group also by span bars
    spans = [x for x, y0, y1, w in ver if y0 <= a["bottom"] + 0.5 and y1 >= b["top"] - 0.5]
    same_extent = abs(a["x0"] - b["x0"]) < 0.5 and abs(a["x1"] - b["x1"]) < 0.5
    if not same_extent or not any(abs(x - a["x0"]) < 2.5 for x in spans):
        return "system"
    if any(a["x0"] + 2.5 < x <= a["x1"] + 0.5 for x in spans):
        return "staff"
    return "group"


def spans_of(page):
    return [(s["bbox"], "".join(c["c"] for c in s["chars"]).strip())
            for b in page.get_text("rawdict")["blocks"] for l in b.get("lines", [])
            for s in l["spans"] if "emmentaler" not in s["font"].lower()]


def name_of(staff, spans):
    names = [t for (x0, y0, x1, y1), t in spans
             if t and x1 <= staff["x0"] + 1 and staff["top"] - 2 <= (y0 + y1) / 2 <= staff["bottom"] + 2]
    return names[-1] if names else ""


def braced(name, braces):
    return any(name in entry for entry in braces)


def gaps_of(pages, kinds):
    # pages: list of (page, hor, ver, staves); yields per page the gaps
    # as (kind, gap) pairs
    left = min((s["x0"] for _, _, _, staves in pages for s in staves), default=0)
    for page, hor, ver, staves in pages:
        spans = spans_of(page)
        found = []
        for a, b in zip(staves, staves[1:]):
            kind = kind_of(a, b, ver)
            if kind != "system":
                if kinds["brace"] and braced(name_of(a, spans), kinds["brace"]) \
                        and not braced(name_of(b, spans), kinds["brace"]):
                    kind = "group"
            elif b["x0"] > left + 1:
                title = any(abs(x0 - left) < 2 and y0 > a["bottom"] and y1 < b["top"]
                            for (x0, y0, x1, y1), t in spans if t)
                kind = "title" if title else "movement"
            found.append((kind, b["top"] - a["bottom"]))
        yield found


def measure(doc, kinds):
    pages = []
    for page in doc:
        hor, ver = lines_of(page)
        pages.append((page, hor, ver, staves_of(hor)))
    for number, ((page, hor, ver, staves), found) in enumerate(zip(pages, gaps_of(pages, kinds)), 1):
        if not staves:
            yield number, None, {}, []
            continue
        # Staff space of staff size 20 or 16, from the measured line distance
        ss = (5 if staves[0]["ss"] > 4.5 else 4) * 72 / 72.27
        gaps = {}
        for kind, gap in found:
            gaps.setdefault(kind, []).append(gap)
        mins = {k: min(v) for k, v in gaps.items()}
        flags = []
        for k, g in mins.items():
            if k == "title":
                continue
            nat, mn = kinds[k]
            if g < (nat - STAFF_HEIGHT) * ss - TOLERANCE:
                flags.append(f"{k}<nat")
            if g < (mn - STAFF_HEIGHT) * ss - TOLERANCE:
                flags.append(f"{k}<min")
        yield number, ss, mins, flags


def pdfs(root):
    for path in sorted(Path(root).rglob("*")):
        if path.suffix == ".pdf":
            yield path.relative_to(root), pymupdf.open(path)
        elif path.name.endswith("-pdfs.zip"):
            with zipfile.ZipFile(path) as z:
                for member in sorted(z.namelist()):
                    if member.endswith(".pdf"):
                        data = z.read(member)
                        yield (f"{path.relative_to(root)}:{member}",
                               pymupdf.open(stream=io.BytesIO(data), filetype="pdf"))


def main():
    conf = load_config(sys.argv[1])
    root = Path(sys.argv[2])
    for name, doc in pdfs(root):
        piece = str(name).split(":")[0].rsplit("/", 1)[0]
        kinds = {**conf["default"], **conf.get(piece, {})}
        paper = "a4" if re.search(r"-a4[.-]", str(name)) else "letter"
        for number, ss, mins, flags in measure(doc, kinds):
            if ss is None:
                print(f"{piece}\t{name}\t{paper}\t{number}/{len(doc)}\t-\t-\t-")
                continue
            gaps = " ".join(f"{k}={v:.3f}/{(kinds[k][0] - STAFF_HEIGHT) * ss:.3f}" if k != "title"
                            else f"{k}={v:.3f}/-"
                            for k, v in sorted(mins.items()))
            print(f"{piece}\t{name}\t{paper}\t{number}/{len(doc)}\t{ss / (72 / 72.27):.3f}\t{gaps}\t{' '.join(flags) or 'ok'}")


if __name__ == "__main__":
    main()
