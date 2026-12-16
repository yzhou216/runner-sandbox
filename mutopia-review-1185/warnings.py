#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare the warnings and errors of two builds of pieces.

Usage: warnings.py OLD NEW LIST

OLD and NEW each hold the log of each piece as PIECE.log.  LIST names the
pieces, one per line.  For each piece, prints the number of lines with
"warning" or "error" in each log, with the temporary directory of the
build removed from file names, and the lines whose count differs.
"""

import collections
import pathlib
import re
import sys

temp = re.compile(r"/\S*?/tmp\.[^/]+/(ly/)?")


def lines(path):
    if not path.exists():
        return None
    count = collections.Counter()
    for line in path.read_text(errors="replace").splitlines():
        if "warning" in line or "error" in line:
            count[temp.sub("", line.strip())] += 1
    return count


old_dir, new_dir, listing = map(pathlib.Path, sys.argv[1:4])
for piece in listing.read_text().split():
    old, new = lines(old_dir / f"{piece}.log"), lines(new_dir / f"{piece}.log")
    if old is None or new is None:
        print(f"{piece}: log missing (old {old is not None}, new {new is not None})")
        continue
    status = "same" if old == new else "different"
    print(f"{piece}: {status}, {sum(old.values())} before, {sum(new.values())} now")
    for line in sorted(set(old) | set(new)):
        if old[line] != new[line]:
            print(f"    {old[line]} -> {new[line]}: {line}")
