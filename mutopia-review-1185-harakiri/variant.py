# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Usage: variant.py DIR VARIANT

Puts back into the -lys directory DIR of a Sceaux edition the lines that
the update to LilyPond 2.26 removed from its staff functions, after each
(push Beam () auto-knee-gap) of common/staff.ily, and, for Phaeton, after
each auto-knee-gap override of the score files of CDAepaphusLibye:
both lines (both), only (remove "Axis_group_engraver") (axis), only
(consists "Hara_kiri_engraver") (consists), or none (head).
"""
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
variant = sys.argv[2]
scheme = {
    "head": [],
    "both": ['(consists "Hara_kiri_engraver")', '(remove "Axis_group_engraver")'],
    "axis": ['(remove "Axis_group_engraver")'],
    "consists": ['(consists "Hara_kiri_engraver")'],
}[variant]
ly = [s.replace("(consists ", "\\consists ").replace("(remove ", "\\remove ").rstrip(")") for s in scheme]

def edit(path, pattern, extra):
    text = path.read_text(encoding="utf-8")
    new, n = re.subn(pattern, lambda m: m.group(0) + extra, text)
    path.write_text(new, encoding="utf-8")
    print(f"{path.relative_to(root)}: {n} insertions of {extra.strip()!r}")

if scheme:
    edit(root / "common/staff.ily", r"\(push Beam \(\) auto-knee-gap\)", " " + " ".join(scheme))
    for score in ("score.ily", "score-voix.ily"):
        p = root / "Lully/Opera/LWV61Phaeton/CDAepaphusLibye" / score
        if p.exists():
            edit(p, r"\\override Beam #'auto-knee-gap = #'\(\)", "\n      " + "\n      ".join(ly))
