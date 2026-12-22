#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare the MIDI files of two engravings of pieces byte for byte.

Usage: midibytes.py OLD NEW LIST

Prints one line per MIDI file, "same" or "different" (or "missing"), the
piece, and the file name, separated by tabs, then a count.
"""

import importlib.util
import pathlib
import sys

sys.dont_write_bytecode = True
here = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("compare", here / "compare.py")
compare = importlib.util.module_from_spec(spec)
spec.loader.exec_module(compare)

old, new = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
counts = {}
for piece in open(sys.argv[3]).read().split():
    a, b = compare.midis(old / piece), compare.midis(new / piece)
    for name in sorted(set(a) | set(b)):
        status = "missing" if name not in a or name not in b else ("same" if a[name] == b[name] else "different")
        counts[status] = counts.get(status, 0) + 1
        print(status, piece, name, sep="\t")
print("#", ", ".join(f"{v} {k}" for k, v in sorted(counts.items())))
