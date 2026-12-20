# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Variants of k581 for the fixes of the fifth review of
# MutopiaProject#1185, each with one piece of appearance code that the
# branch removes put back.  Usage: k581-variants.py DIR, where DIR holds
# the copies k581-markiv and k581-raise of k581 as the branch has it.
#
# k581-markiv  defs.ly with the
#              \override Score.RehearsalMark #'extra-offset = #'(1.0 . 1.5)
#              of markingsIV, which moves the marks of the fourth movement.
# k581-raise   violin1-ii.ly with the \raiseScript before the turns of bars
#              25 and 75 of the second movement.
import pathlib
import sys

top = pathlib.Path(sys.argv[1])
edits = {
    "k581-markiv": {
        "defs.ly": (
            "markingsIV =  {\n",
            "markingsIV =  {\n"
            "  \\override Score.RehearsalMark #'extra-offset = #'(1.0 . 1.5)\n",
            1,
        ),
    },
    "k581-raise": {
        "violin1-ii.ly": (
            "  | a[ e16.(\\turn fis32] a8 g4  fis8) ~\n",
            "  | a[ \\raiseScript e16.(\\turn fis32] a8 g4  fis8) ~\n",
            2,
        ),
    },
}
for variant, files in edits.items():
    for name, (old, new, count) in files.items():
        path = top / variant / "k581-lys" / name
        text = path.read_text()
        assert text.count(old) == count, (path, old)
        path.write_text(text.replace(old, new))
        print(f"{path}: written")
