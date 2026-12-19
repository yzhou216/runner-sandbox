# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Variants of k581 for the fifth review of MutopiaProject#1185.  Usage:
# k581-variants.py DIR, where DIR holds the copies k581-nolower and
# k581-crescl of k581 as the branch has it.
#
# k581-nolower  violin2-iii.ly without the \lowerText before "f senza
#               sordino" on the upbeat of the third movement.
# k581-crescl   the \lowerText before the \cresc of bar 57 of the first
#               movement in violin1-i.ly, violin2-i.ly, and viola-i.ly,
#               as before 2290cd17f.
import pathlib
import sys

top = pathlib.Path(sys.argv[1])
edits = {
    "k581-nolower": {
        "violin2-iii.ly": (
            "    \\lowerText a4\\f-\\markup { \\italic { senza sordino } }\n",
            "    a4\\f-\\markup { \\italic { senza sordino } }\n",
        ),
    },
    "k581-crescl": {
        "violin1-i.ly": (
            "    | e)[\\cresc e e e] e4 r\n",
            "    | \\lowerText   e)[\\cresc e e e] e4 r\n",
        ),
        "violin2-i.ly": (
            "    | c)[\\cresc c c c] c4 r\n",
            "    | \\lowerText   c)[\\cresc c c c] c4 r\n",
        ),
        "viola-i.ly": (
            "    | g[\\cresc g g g] g4 r\n",
            "    | \\lowerText  g[\\cresc g g g] g4 r\n",
        ),
    },
}
for variant, files in edits.items():
    for name, (old, new) in files.items():
        path = top / variant / "k581-lys" / name
        text = path.read_text()
        assert text.count(old) == 1, (path, old)
        path.write_text(text.replace(old, new))
        print(f"{path}: written")
