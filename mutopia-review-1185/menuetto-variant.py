# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Variant of k581 for the review of the removal of the offset of the marks
# of the third movement.  Usage: menuetto-variant.py DIR, where DIR holds
# the copy k581-menuetto-offset of k581.  The copy gets back the line of
# markingsIII in defs.ly that the removal takes out,
# \override Score.RehearsalMark #'extra-offset = #'(0.0 . 1.5).
import pathlib
import sys

path = pathlib.Path(sys.argv[1]) / "k581-menuetto-offset" / "k581-lys" / "defs.ly"
head = "markingsIII =  {\n  \\mark"
line = "markingsIII =  {\n  \\override Score.RehearsalMark #'extra-offset = #'(0.0 . 1.5)\n  \\mark"
text = path.read_text()
assert text.count(head) == 1, (path, head)
path.write_text(text.replace(head, line))
print(f"{path}: written")
