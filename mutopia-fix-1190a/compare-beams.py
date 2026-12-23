#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare the beams of two engravings of pieces.

Usage: compare-beams.py OLD NEW PIECES OUT

OLD and NEW hold beams/PIECE/ENTRY.beams, one line per beam with the
moments of its stems in whole notes, as beamdump-old.ly and
beamdump-new.ly print them.  For each piece of the file PIECES, the beams
of each entry are compared as multisets.  OUT/beams.tsv gets piece,
entries, beams in OLD, beams in NEW, beams only in OLD, beams only in NEW;
OUT/beams-diff.txt lists the beams that differ, by first moment.
"""

import pathlib
import sys
from collections import Counter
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


def beams(path):
    if not path.exists():
        return None
    out = Counter()
    for line in path.read_text(errors="replace").splitlines():
        tokens = line.split()
        try:
            key = tuple(moment(t) for t in tokens)
        except (ValueError, ZeroDivisionError):
            # Line that other output of LilyPond split
            continue
        if key:
            out[key] += 1
    return out


def main(argv):
    old, new, pieces, out = map(pathlib.Path, argv[1:5])
    out.mkdir(parents=True, exist_ok=True)
    rows, diff = [], []
    for piece in pieces.read_text().split():
        files = sorted({p.relative_to(root / "beams" / piece)
                        for root in (old, new)
                        for p in (root / "beams" / piece).rglob("*.beams")})
        n_old = n_new = only_old = only_new = 0
        for rel in files:
            a = beams(old / "beams" / piece / rel)
            b = beams(new / "beams" / piece / rel)
            if a is None or b is None:
                diff.append(f"{piece}/{rel}: missing in {'old' if a is None else 'new'}")
                a, b = a or Counter(), b or Counter()
            n_old += sum(a.values())
            n_new += sum(b.values())
            oa, ob = a - b, b - a
            only_old += sum(oa.values())
            only_new += sum(ob.values())
            if oa or ob:
                diff.append(f"== {piece}/{rel}: {sum(oa.values())} only in old, {sum(ob.values())} only in new")
                items = sorted([(k[0], "old", k) for k in oa.elements()] +
                               [(k[0], "new", k) for k in ob.elements()],
                               key=lambda x: (x[0][0] if x[0][0] is not None else -1, x[1]))
                for first, side, k in items[:400]:
                    diff.append(f"  {side} {' '.join(show(m) for m in k)}")
                if len(items) > 400:
                    diff.append(f"  ... {len(items) - 400} more")
        rows.append((piece, len(files), n_old, n_new, only_old, only_new))
    with open(out / "beams.tsv", "w") as f:
        f.write("piece\tentries\told\tnew\tonly_old\tonly_new\n")
        for r in rows:
            f.write("\t".join(map(str, r)) + "\n")
    (out / "beams-diff.txt").write_text("\n".join(diff) + "\n")
    same = sum(1 for r in rows if r[2] and r[4] == 0 and r[5] == 0)
    print(f"{same} of {len(rows)} pieces have the same beams")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
