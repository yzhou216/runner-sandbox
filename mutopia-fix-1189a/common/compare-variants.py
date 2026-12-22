# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare the evidence of two variants.

Usage: compare-variants.py A B

A and B are the evidence/ directories of two runs of run-variant.sh.
Prints the PDFs whose pages differ (by the hash of each rendered page),
the MIDI files whose notes differ, and the messages of the logs that
only one of them has, with their counts.
"""
import collections
import pathlib
import re
import sys

a, b = (pathlib.Path(x) for x in sys.argv[1:3])


def pages(d):
    out = collections.OrderedDict()
    for line in (d / "pages.txt").read_text().splitlines():
        path, what, value = line.split("\t")
        key = re.sub(r"^allpdf/", "", path)
        out.setdefault(key, {})[what] = value
    return out


def notes(d):
    out = {}
    for f in sorted((d / "midi").rglob("*.notes")):
        out[str(f.relative_to(d / "midi"))] = f.read_text().splitlines()
    return out


def messages(d):
    out = collections.Counter()
    piece = None
    for line in (d / "warnings.txt").read_text().splitlines():
        if line.startswith("== "):
            piece = line[3:]
            continue
        m = re.match(r"\s*(\d+) (.*)", line)
        if m and piece:
            text = re.sub(r"ly/[^:]*?/", "", m.group(2))
            out[(piece, text)] += int(m.group(1))
        elif piece:
            out[(piece, line.strip())] += 1
    return out


pa, pb = pages(a), pages(b)
print(f"PDFs: {len(pa)} in A, {len(pb)} in B")
for key in sorted(set(pa) | set(pb)):
    x, y = pa.get(key), pb.get(key)
    if x is None or y is None:
        print(f"  only in {'B' if x is None else 'A'}: {key}")
        continue
    diff = [k for k in sorted(set(x) | set(y), key=lambda k: (len(k), k)) if x.get(k) != y.get(k)]
    if diff:
        print(f"  differs: {key}: {', '.join(diff[:40])}{' ...' if len(diff) > 40 else ''}")
    else:
        print(f"  same: {key}")
na, nb = notes(a), notes(b)
print(f"MIDI: {len(na)} in A, {len(nb)} in B")
for key in sorted(set(na) | set(nb)):
    x, y = na.get(key), nb.get(key)
    if x is None or y is None:
        print(f"  only in {'B' if x is None else 'A'}: {key}")
    elif x != y:
        cx, cy = collections.Counter(x), collections.Counter(y)
        print(f"  differs: {key}: {len(x)} vs {len(y)} notes; only A {sum((cx - cy).values())}, only B {sum((cy - cx).values())}")
        for n in sorted((cx - cy).elements())[:10]:
            print(f"    A only: {n}")
        for n in sorted((cy - cx).elements())[:10]:
            print(f"    B only: {n}")
    else:
        print(f"  same: {key}")
ma, mb = messages(a), messages(b)
print("Messages that differ (count in A, count in B):")
for key in sorted(set(ma) | set(mb)):
    if ma.get(key, 0) != mb.get(key, 0):
        print(f"  {ma.get(key, 0):5d} {mb.get(key, 0):5d}  {key[0]}: {key[1][:200]}")
