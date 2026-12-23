# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Compares consecutive states of a piece that variants.sh engraved.
#
# Usage: compare-states.py DIR LABEL...
#
# DIR holds one directory per LABEL, in the order given.  For each pair of
# consecutive labels A and B, prints the make status of each, the warnings
# that only one of them has (with line and column numbers dropped, so that
# a shifted line does not count), the PDFs whose page count or pages
# differ (pages compared as pixels at 50 dpi), and the MIDI files whose
# notes differ (midi-notes.py).  Writes DIR/B.pages with one line per
# differing page, "PDF_A PDF_B PAGE", for the collision scan; PDF_A or
# PDF_B is "-" when the page is missing in that state.
import collections
import importlib.util
import os
import re
import sys
import zipfile

import pymupdf

here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("midi_notes", os.path.join(here, "midi-notes.py"))
midi_notes = importlib.util.module_from_spec(spec)
spec.loader.exec_module(midi_notes)

root, labels = sys.argv[1], sys.argv[2:]


def unpack(state):
    # Extract the zips of the published files once, each into a directory
    # of its own under state/x, since the A4 and letter zips hold files of
    # the same names; key each file by its path under x
    dist = os.path.join(root, state, "dist")
    x = os.path.join(root, state, "x")
    if not os.path.isdir(x):
        os.makedirs(x)
        if os.path.isdir(dist):
            for name in sorted(os.listdir(dist)):
                path = os.path.join(dist, name)
                if name.endswith(".zip") and not name.endswith("-lys.zip"):
                    zipfile.ZipFile(path).extractall(os.path.join(x, name[:-4]))
                elif name.endswith((".pdf", ".mid", ".midi")):
                    os.link(path, os.path.join(x, name))
    files = {}
    for base, _, names in os.walk(x):
        for name in names:
            path = os.path.join(base, name)
            files[os.path.relpath(path, x)] = path
    return files


def warnings(state):
    path = os.path.join(root, state, "warnings.txt")
    c = collections.Counter()
    if os.path.exists(path):
        for line in open(path, errors="replace"):
            m = re.match(r"\s*(\d+) (.*)", line.rstrip("\n"))
            if m:
                text = re.sub(r":\d+:\d+:", ":", m.group(2))
                text = re.sub(r":\d+:", ":", text)
                c[text] += int(m.group(1))
    return c


def status(state):
    path = os.path.join(root, state, "STATUS")
    make = open(path).read().strip() if os.path.exists(path) else "missing"
    meta = os.path.join(root, state, "meta.scm")
    m = re.search(r"\(status \. (\w+)\)", open(meta).read()) if os.path.exists(meta) else None
    return f"make {make}, piece {m.group(1) if m else 'missing'}"


def pixels(doc, n):
    pix = doc[n].get_pixmap(dpi=50, colorspace=pymupdf.csGRAY)
    return pix.samples


def held(path):
    # Notes struck again while sounding, and notes never released, per
    # track, channel and key
    data = open(path, "rb").read()
    i = 8 + int.from_bytes(data[4:8], "big")
    again = unreleased = 0
    while i + 8 <= len(data):
        size = int.from_bytes(data[i + 4:i + 8], "big")
        end = i + 8 + size
        if data[i:i + 4] == b"MTrk":
            j, status, on = i + 8, 0, collections.Counter()
            while j < end:
                _, j = midi_notes.read_varlen(data, j)
                byte = data[j]
                if byte == 0xFF:
                    n, j = midi_notes.read_varlen(data, j + 2)
                    j += n
                    continue
                if byte in (0xF0, 0xF7):
                    n, j = midi_notes.read_varlen(data, j + 1)
                    j += n
                    continue
                if byte & 0x80:
                    status = byte
                    j += 1
                kind = status & 0xF0
                if kind in (0xC0, 0xD0):
                    j += 1
                    continue
                key, vel = data[j], data[j + 1]
                j += 2
                k = (status & 0x0F, key)
                if kind == 0x90 and vel > 0:
                    if on[k]:
                        again += 1
                    on[k] += 1
                elif kind == 0x80 or (kind == 0x90 and vel == 0):
                    if on[k]:
                        on[k] -= 1
            unreleased += sum(on.values())
        i = end
    return again, unreleased


for a, b in zip(labels, labels[1:]):
    print(f"=== {a} -> {b}")
    print(f"status {status(a)} -> {status(b)}")
    wa, wb = warnings(a), warnings(b)
    for text in sorted(set(wa) | set(wb)):
        if wa[text] != wb[text]:
            print(f"warning {wa[text]} -> {wb[text]}: {text}")
    fa, fb = unpack(a), unpack(b)
    pages = []
    for name in sorted(set(fa) | set(fb)):
        if not name.endswith(".pdf"):
            continue
        if name not in fa or name not in fb:
            print(f"pdf {name}: only in {a if name in fa else b}")
            continue
        da, db = pymupdf.open(fa[name]), pymupdf.open(fb[name])
        diff = [n + 1 for n in range(min(da.page_count, db.page_count)) if pixels(da, n) != pixels(db, n)]
        extra = list(range(min(da.page_count, db.page_count) + 1, max(da.page_count, db.page_count) + 1))
        if diff or extra:
            print(f"pdf {name}: pages {da.page_count} -> {db.page_count}; differ {diff}; only in one {extra}")
        for n in diff + extra:
            pa = fa[name] if n <= da.page_count else "-"
            pb = fb[name] if n <= db.page_count else "-"
            pages.append(f"{pa} {pb} {n}")
    for name in sorted(set(fa) | set(fb)):
        if not name.endswith((".mid", ".midi")):
            continue
        if name not in fa or name not in fb:
            print(f"midi {name}: only in {a if name in fa else b}")
            continue
        ca, cb = midi_notes.notes(fa[name]), midi_notes.notes(fb[name])
        ha, hb = held(fa[name]), held(fb[name])
        if ha != hb or ha != (0, 0):
            print(f"midi {name}: struck while sounding, never released: {ha} -> {hb}")
        if ca != cb:
            only_a = sorted((ca - cb).elements())
            only_b = sorted((cb - ca).elements())
            print(f"midi {name}: notes {sum(ca.values())} -> {sum(cb.values())}; only in {a}: {len(only_a)}; only in {b}: {len(only_b)}")
            for onset, pitch in only_a[:12]:
                print(f"  - {onset} {pitch}")
            for onset, pitch in only_b[:12]:
                print(f"  + {onset} {pitch}")
    with open(os.path.join(root, b + ".pages"), "w") as f:
        f.write("".join(p + "\n" for p in pages))
