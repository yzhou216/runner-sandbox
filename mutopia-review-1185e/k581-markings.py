# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Variant k581-nomarkiv of k581 for the fifth review of
# MutopiaProject#1185: defs.ly without the
# \override Score.RehearsalMark #'extra-offset = #'(1.0 . 1.5) of
# markingsIV, which moves the marks of the fourth movement.  Usage:
# k581-markings.py DIR, where DIR/k581-nomarkiv is a copy of k581.
import pathlib
import sys

path = pathlib.Path(sys.argv[1]) / "k581-nomarkiv" / "k581-lys" / "defs.ly"
old = "markingsIV =  {\n  \\override Score.RehearsalMark #'extra-offset = #'(1.0 . 1.5)\n"
new = "markingsIV =  {\n"
text = path.read_text()
assert text.count(old) == 1, (path, old)
path.write_text(text.replace(old, new))
print(f"{path}: written")
