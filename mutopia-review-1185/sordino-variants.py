# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Variants of bar 1 of the second movement of k581 for the review of the
# removal of the offsets of "p con sordino".  Usage: sordino-variants.py DIR,
# where DIR holds the copies k581-offsets and k581-nooffsets of k581.
# k581-offsets has the lines of the branch before the removal: the markup
# "p con sordino" with \LowerText in violin1-ii.ly and with
# \once \override TextScript #'extra-offset = #'(0 . -3.5) in violin2-ii.ly.
# k581-nooffsets has the markup without them, as after the removal and
# before the p is written as a dynamic.
import pathlib
import sys

top = pathlib.Path(sys.argv[1])
lines = {
    "violin1-ii.ly": (
        "  fis8[(\\p_\\markup { \\italic { con sordino } }\n",
        "  \\LowerText  fis8[(_\\markup { \\dynamic p \\italic { con sordino } }\n",
        "  fis8[(_\\markup { \\dynamic p \\italic { con sordino } }\n",
    ),
    "violin2-ii.ly": (
        "  d8[(\\p_\\markup { \\italic { con sordino } }\n",
        "  \\once \\override TextScript\n  #'extra-offset = #'(0 . -3.5)\n"
        "  d8[(_\\markup { \\dynamic p \\italic { con sordino } }\n",
        "  d8[(_\\markup { \\dynamic p \\italic { con sordino } }\n",
    ),
}
for name, (head, offsets, nooffsets) in lines.items():
    for variant, line in (("offsets", offsets), ("nooffsets", nooffsets)):
        path = top / f"k581-{variant}" / "k581-lys" / name
        text = path.read_text()
        assert text.count(head) == 1, (path, head)
        path.write_text(text.replace(head, line))
        print(f"{path}: written")
