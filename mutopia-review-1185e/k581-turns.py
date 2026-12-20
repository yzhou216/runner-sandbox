# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Variant k581-noturn of k581 for the fifth review of
# MutopiaProject#1185: violin1-ii.ly without the two \raiseScript before
# the turns of bars 25 and 75 of the second movement, which move them one
# staff space up.  Usage: k581-turns.py DIR, where DIR/k581-noturn is a
# copy of k581.
import pathlib
import sys

path = pathlib.Path(sys.argv[1]) / "k581-noturn" / "k581-lys" / "violin1-ii.ly"
old = "  | a[ \\raiseScript e16.(\\turn fis32] a8 g4  fis8) ~\n"
new = "  | a[ e16.(\\turn fis32] a8 g4  fis8) ~\n"
text = path.read_text()
assert text.count(old) == 2, (path, old)
path.write_text(text.replace(old, new))
print(f"{path}: written")
