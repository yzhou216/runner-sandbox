#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Comparison of the PDF and MIDI files of pieces from two engravings.

Usage: ci3.py OLD NEW LIST

OLD and NEW each hold a directory per piece, PIECE/, as piece build writes
it (NAME.pdf, NAME.midi) or as the build of master publishes it
(NAME-a4-pdfs.zip, NAME-mids.zip, NAME-a4.pdf, NAME.mid).  A published PDF
is compared under its paper size, a4/NAME.pdf; a PDF that piece build
writes at the default paper size is compared as a4/NAME.pdf, and the
letter PDFs of the build of master are left out.  A .midi file is compared as .mid.
LIST names the pieces, one per line.

For each file, prints whether the bytes are the same.  For a PDF whose
bytes differ, compares the number of pages, the staff positions of each
page to 0.01 pt, the text of each page, the pixels of each page rendered
at 36 dpi, and the targets of the links; for a MIDI file whose bytes
differ, the bytes after the header chunk.  Exits with status 1 when any
MIDI file, number of pages, staff position, text, or rendering differs,
or when a file is missing on one side.
"""

import collections
import pathlib
import sys
import zipfile

import pymupdf


def files(directory):
    """PDF and MIDI files of a piece as a map from name to bytes"""
    result = {}
    if not directory.is_dir():
        return result
    for path in sorted(directory.iterdir()):
        name = path.name
        if name.endswith("-pdfs.zip"):
            if name.endswith("-let-pdfs.zip"):
                continue
            with zipfile.ZipFile(path) as archive:
                for info in archive.infolist():
                    if info.filename.endswith(".pdf"):
                        result[f"a4/{pathlib.PurePath(info.filename).name}"] = archive.read(info)
        elif name.endswith("-mids.zip"):
            with zipfile.ZipFile(path) as archive:
                for info in archive.infolist():
                    if info.filename.endswith(".mid"):
                        result[pathlib.PurePath(info.filename).name] = archive.read(info)
        elif name.endswith("-let.pdf"):
            continue
        elif name.endswith("-a4.pdf"):
            result[f"a4/{name[: -len('-a4.pdf')]}.pdf"] = path.read_bytes()
        elif name.endswith(".pdf"):
            result[f"a4/{name}"] = path.read_bytes()
        elif name.endswith(".midi"):
            result[name[: -len(".midi")] + ".mid"] = path.read_bytes()
        elif name.endswith(".mid"):
            result[name] = path.read_bytes()
    return result


# Staff detection of layout.py
def staves(page):
    ys = collections.Counter()
    for drawing in page.get_drawings():
        for item in drawing["items"]:
            if item[0] == "l":
                p, q = item[1], item[2]
                if abs(p.y - q.y) < 0.01 and abs(q.x - p.x) > 0.5 * page.rect.width:
                    ys[round(p.y, 2)] += 1
            elif item[0] == "re":
                r = item[1]
                if r.height < 1.0 and r.width > 0.5 * page.rect.width:
                    ys[round((r.y0 + r.y1) / 2, 2)] += 1
    lines = sorted(ys)
    result, i = [], 0
    while i + 4 < len(lines):
        five = lines[i:i + 5]
        steps = [b - a for a, b in zip(five, five[1:])]
        if max(steps) - min(steps) < 0.3 and max(steps) < 10:
            result.append((five[0], five[4]))
            i += 5
        else:
            i += 1
    return result


def pages(data):
    doc = pymupdf.open(stream=data, filetype="pdf")
    out = []
    for page in doc:
        pix = page.get_pixmap(dpi=36)
        links = sorted(link.get("uri") or str(link.get("page")) for link in page.get_links())
        out.append(([round(top, 2) for top, _ in staves(page)], " ".join(page.get_text("text").split()), pix.samples, links))
    return out


def compare_pdf(a, b):
    """Kinds of differences between two PDFs, with the pages for each"""
    pa, pb = pages(a), pages(b)
    kinds = {}
    if len(pa) != len(pb):
        kinds["pages"] = f"{len(pa)} pages before, {len(pb)} now"
    for kind, index in (("staves", 0), ("text", 1), ("pixels", 2), ("links", 3)):
        differ = [n + 1 for n, (x, y) in enumerate(zip(pa, pb)) if x[index] != y[index]]
        if differ:
            kinds[kind] = differ
    links = (sum(len(p[3]) for p in pa), sum(len(p[3]) for p in pb))
    return kinds, links


def midi_body(data):
    """MIDI bytes after the header chunk"""
    return data[14:] if data[:4] == b"MThd" else data


def main(old_dir, new_dir, listing):
    status = 0
    totals = collections.Counter()
    for piece in listing.read_text().split():
        old, new = files(old_dir / piece), files(new_dir / piece)
        for name in sorted(set(old) | set(new)):
            kind = "pdf" if name.endswith(".pdf") else "midi"
            if name not in old or name not in new:
                print(f"{piece}\t{name}\tonly {'now' if name in new else 'before'}")
                totals[f"{kind} missing"] += 1
                status = 1
                continue
            if old[name] == new[name]:
                print(f"{piece}\t{name}\tsame bytes")
                totals[f"{kind} same bytes"] += 1
                continue
            if kind == "midi":
                body = "same tracks" if midi_body(old[name]) == midi_body(new[name]) else "different tracks"
                print(f"{piece}\t{name}\tdifferent bytes, {body}")
                totals[f"midi different bytes, {body}"] += 1
                status = 1
                continue
            kinds, links = compare_pdf(old[name], new[name])
            serious = {k: v for k, v in kinds.items() if k != "links"}
            detail = "; ".join(f"{k} differ on pages {v}" if isinstance(v, list) else v for k, v in kinds.items())
            print(f"{piece}\t{name}\tdifferent bytes; links {links[0]} before, {links[1]} now"
                  + (f"; {detail}" if detail else "; same pages, staves, text, and rendering"))
            totals["pdf different bytes" + (", " + ", ".join(sorted(serious)) if serious else ", same rendering")] += 1
            if serious:
                status = 1
    print("#", ", ".join(f"{v} {k}" for k, v in sorted(totals.items())))
    return status


if __name__ == "__main__":
    sys.exit(main(*map(pathlib.Path, sys.argv[1:4])))
