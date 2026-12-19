# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: python3 -I resolve.py FILE...
# Resolves the diff3 conflicts of a revert in each FILE: takes the side of
# the revert (theirs) and drops from it the lines that HEAD removed from the
# base.  A theirs line that begins with \break keeps only the rest when HEAD
# removed that \break.
import re, sys
from collections import Counter

block = re.compile(r"^<<<<<<< [^\n]*\n(.*?)^\|\|\|\|\|\|\| [^\n]*\n(.*?)^=======\n(.*?)^>>>>>>> [^\n]*\n",
                   re.M | re.S)

def resolve(m):
    ours, base, theirs = (s.splitlines(keepends=True) for s in m.groups())
    removed = Counter(base) - Counter(ours)
    out = []
    for line in theirs:
        if removed[line]:
            removed[line] -= 1
            continue
        b = re.match(r"^([ \t]*)\\break(\\.*\n)$", line)
        if b and removed[b.group(1) + "\\break\n"]:
            removed[b.group(1) + "\\break\n"] -= 1
            line = b.group(1) + b.group(2)
        out.append(line)
    if sum(removed.values()):
        sys.exit(f"unmatched removals: {dict(+removed)}")
    return "".join(out)

for path in sys.argv[1:]:
    text = open(path, encoding="utf-8").read()
    new, n = block.subn(resolve, text)
    open(path, "w", encoding="utf-8").write(new)
    print(path.rsplit("/", 1)[-1], n)
