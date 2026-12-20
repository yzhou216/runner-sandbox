# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Variants of k581 for the review of MutopiaProject#1185 at 2b98cb87e,
# each without one kind of the appearance code that the branch keeps.
# Usage: k581-variants.py DIR, where DIR holds the copies k581-bare and
# k581-nodir of k581 as the branch has it.
#
# k581-bare   none of the extra-offset helpers of defs.ly (\raiseScript,
#             \lowerScript, \lowerDynamics, \lowerText, and the others do
#             nothing), no extra-offset of the marks of markingsI and
#             markingsII, and no \override Script.extra-offset in
#             clarinet-i.ly.
# k581-nodir  no stem, slur, or beam direction commands and no
#             script-priority overrides.
import pathlib
import re
import sys

top = pathlib.Path(sys.argv[1])
helpers = ["raiseDynamics", "RaiseDynamics", "lowerDynamics", "LowerDynamics",
           "RaiseText", "raiseText", "lowerText", "LowerText", "lowerScript",
           "raiseScript", "RaiseScript", "parentShift", "ParentShift"]


def edit(variant, name, pairs):
    path = top / variant / "k581-lys" / name
    text = path.read_text()
    for old, new, count in pairs:
        assert text.count(old) == count, (path, old, text.count(old))
        text = text.replace(old, new)
    path.write_text(text)
    print(f"{path}: written")


edit("k581-bare", "defs.ly", [
    ("  \\override Score.RehearsalMark #'extra-offset = #'(0.0 . 1.5)\n", "", 1),
    ("  \\override Score.RehearsalMark #'extra-offset = #'(0.0 . 1.0)\n", "", 1),
    ("rbcOne = ", "".join(f"{h} = {{}}\n" for h in helpers) + "\nrbcOne = ", 1),
])
edit("k581-bare", "clarinet-i.ly", [
    ("    \\override Script.extra-offset = #'(0.0 . 1.0)\n", "", 1),
    ("    \\revert Script.extra-offset\n", "", 1),
])

direction = re.compile(r"\\(stem|slur)(Up|Down|Neutral)\b|\\once \\override Beam\.direction = #-1 "
                       r"|\\once \\override TextScript #'script-priority = #-100")
for path in sorted((top / "k581-nodir" / "k581-lys").glob("*.ly")):
    text = path.read_text()
    new = direction.sub("", text)
    if new != text:
        path.write_text(new)
        print(f"{path}: {len(direction.findall(text))} removed")
