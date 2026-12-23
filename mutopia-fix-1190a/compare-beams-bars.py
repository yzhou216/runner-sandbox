#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare the beams of an old engraving with those of a new one, by bar.

Usage: compare-beams-bars.py OLD NEW PIECES OUT

OLD holds beams/PIECE/ENTRY.beams as beamdump-old.ly prints them, one line
per beam with the moments of its stems.  NEW holds the same files as
beamdump-bars.ly prints them, with "#" and the bar number of each stem
after the moments.  The beams of each entry are compared as multisets of
moment tuples, and each moment of a beam that differs is given the bar
that NEW gives that moment (or the bar of the latest earlier moment,
marked with ~).  OUT/beams.tsv gets piece, entries, beams in OLD and NEW,
beams only in OLD and only in NEW, and the bars where they differ;
OUT/beams-diff.txt lists the differing beams with their bars.
"""

import bisect
import pathlib
import sys
from collections import Counter, defaultdict
from fractions import Fraction


def moment(token):
    if token == "?":
        return (None, None)
    main, _, grace = token.partition("g")
    return (Fraction(main), Fraction(grace) if grace else Fraction(0))


def show(m):
    main, grace = m
    if main is None:
        return "?"
    return f"{main}" + (f"g{grace}" if grace else "")


def read(path, with_bars):
    beams, bars = Counter(), defaultdict(set)
    if not path.exists():
        return None, bars
    for line in path.read_text(errors="replace").splitlines():
        left, _, right = line.partition("#")
        try:
            key = tuple(moment(t) for t in left.split())
        except (ValueError, ZeroDivisionError):
            continue
        if not key:
            continue
        beams[key] += 1
        if with_bars:
            for m, b in zip(key, right.split()):
                if b != "?" and m[0] is not None:
                    bars[m[0]].add(int(b))
    return beams, bars


def bar_of(m, bars, keys):
    if m[0] is None:
        return "?"
    if m[0] in bars:
        return "/".join(str(b) for b in sorted(bars[m[0]]))
    i = bisect.bisect_right(keys, m[0]) - 1
    if i < 0:
        return "~1"
    return "~" + "/".join(str(b) for b in sorted(bars[keys[i]]))


def main(argv):
    old, new, pieces, out = map(pathlib.Path, argv[1:5])
    out.mkdir(parents=True, exist_ok=True)
    rows, diff = [], []
    for piece in pieces.read_text().split():
        files = sorted({p.relative_to(root / "beams" / piece)
                        for root in (old, new)
                        for p in (root / "beams" / piece).rglob("*.beams")})
        n_old = n_new = only_old = only_new = 0
        piece_bars = []
        for rel in files:
            a, _ = read(old / "beams" / piece / rel, False)
            b, bars = read(new / "beams" / piece / rel, True)
            if a is None or b is None:
                diff.append(f"{piece}/{rel}: missing in {'old' if a is None else 'new'}")
                piece_bars.append(f"{rel}: missing in {'old' if a is None else 'new'}")
                continue
            keys = sorted(bars)
            n_old += sum(a.values())
            n_new += sum(b.values())
            oa, ob = a - b, b - a
            only_old += sum(oa.values())
            only_new += sum(ob.values())
            if oa or ob:
                diff.append(f"== {piece}/{rel}: {sum(oa.values())} only in old, "
                            f"{sum(ob.values())} only in new")
                items = sorted([(k, "old") for k in oa.elements()] + [(k, "new") for k in ob.elements()],
                               key=lambda x: (x[0][0][0] if x[0][0][0] is not None else -1, x[1]))
                entry_bars = set()
                for k, side in items:
                    bs = [bar_of(m, bars, keys) for m in k]
                    entry_bars.update(x.lstrip("~") for x in (bs[0], bs[-1]))
                    diff.append(f"  {side} bar {bs[0]}-{bs[-1]}: {' '.join(show(m) for m in k)}")

                def order(x):
                    try:
                        return int(x.split("/")[0])
                    except ValueError:
                        return 10**9
                piece_bars.append(f"{rel}: " + " ".join(sorted(entry_bars, key=order)))
        rows.append((piece, len(files), n_old, n_new, only_old, only_new, "; ".join(piece_bars)))
    with open(out / "beams.tsv", "w") as f:
        f.write("piece\tentries\told\tnew\tonly_old\tonly_new\tbars\n")
        for r in rows:
            f.write("\t".join(map(str, r)) + "\n")
    (out / "beams-diff.txt").write_text("\n".join(diff) + "\n")
    same = sum(1 for r in rows if r[2] and r[4] == 0 and r[5] == 0)
    print(f"{same} of {len(rows)} pieces have the same beams")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
