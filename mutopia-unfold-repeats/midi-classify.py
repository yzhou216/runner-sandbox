#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Classify the differences between the notes of two MIDI files.

Usage: midi-classify.py OLD NEW

Each note that only one file has falls in one of these classes:
  unison-extra   the other file has the same onset and pitch fewer times
  held-in-new    only in OLD, while NEW holds the same pitch over its onset
                 (a tie that NEW plays and OLD struck again)
  held-in-old    only in NEW, while OLD holds the same pitch over its onset
  other          anything else
Prints the count of each class per side and per track, and the notes of
the class other.
"""

import sys
from collections import Counter, defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
notes = __import__("midi-tracks").notes


def held(lst, onset, pitch):
    return any(p == pitch and s < onset < s + d for (_, s, p, d) in lst)


def classify(mine, other, only):
    co = Counter((n[1], n[2]) for n in other)
    left = Counter(only)
    out = []
    for n in sorted(mine, key=lambda n: (n[1], n[2])):
        k = (n[1], n[2])
        if left[k] <= 0:
            continue
        left[k] -= 1
        if co[k] > 0:
            cls = "unison-extra"
        elif held(other, n[1], n[2]):
            cls = "held"
        else:
            cls = "other"
        out.append((cls, n))
    return out


def main():
    old, new = notes(sys.argv[1]), notes(sys.argv[2])
    co = Counter((n[1], n[2]) for n in old)
    cn = Counter((n[1], n[2]) for n in new)
    res_old = classify(old, new, co - cn)
    res_new = classify(new, old, cn - co)
    summary = Counter()
    for side, res in (("only-old", res_old), ("only-new", res_new)):
        for cls, n in res:
            label = cls
            if cls == "held":
                label = "held-in-new" if side == "only-old" else "held-in-old"
            summary[(side, label, n[0])] += 1
    for k, v in sorted(summary.items()):
        print(v, *k)
    for side, res in (("only-old", res_old), ("only-new", res_new)):
        for cls, n in res:
            if cls == "other":
                print(side, "other", n[0], n[1], float(n[1]), n[2], n[3])


main()
