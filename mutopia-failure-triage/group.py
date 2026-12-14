# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Assign each failing piece to the group of its root cause.

Usage: python3 -I group.py SIGNATURES

SIGNATURES is the output of first-error.py.  It prints
PIECE<TAB>GROUP<TAB>SIGNATURE for each piece, in the order of the input.
The rules are tried in order, on the signature and then on the detail.
"""

import re
import sys

RULES = [
    ("layout-spacing", r"Unbound variable: staff-space"),
    ("auto-beam", r"auto-beam-setting|default-auto-beam-settings|auto beam settings"),
    ("unfold-repeats", r"unfold-repeats"),
    ("string-concat", r"unexpected '\+'"),
    ("deprecated-cresc", r"\\deprecated(cresc|dim|endcresc|enddim)"),
    ("old-relative", r"old-relative"),
    ("q-variable", r"unexpected CHORD_REPETITION"),
    ("set-octavation", r"set-octavation"),
    ("markup-order", r"Not a markup command: (invisible|titre|chapter-title|instrument-name)"),
    ("script-symbols", r"cdr: Wrong type argument in position 1 \(expecting pair\): #f|zero\?: Wrong type argument"),
    ("make-moment-crash", r"negative shift count"),
    ("define-in-expression", r"definition in expression context"),
    ("relative-language", r"Expecting music, found \"c\""),
    ("lyricsto-lyricmode", r"unexpected \\lyricmode"),
    ("make-pango", r"make-pango-font-tree"),
    ("removed-callbacks", r"calc-max-stretch|accidental-interface::width"),
    ("ottava-bar", r"Unbound variable: #\{-?[0-9]"),
    ("version", r"Invalid version string|no \\version statement"),
    ("entries", r"^no file to engrave|^LilyPond wrote no PDF"),
    ("crash-unset-timing", r"LilyPond crashed: Segmentation fault"),
    ("page-break-abort", r"LilyPond crashed: Aborted"),
    ("guile-underscore", r"bad use of .\_. syntactic keyword"),
    ("dotted-pair", r"\(vert \. horiz\)"),
    ("context-propop", r"syntax error, unexpected \\(set|override)"),
    ("guile-format", r"format: (expected a string for format string|bad destination)"),
    ("misc", r"unexpected STRING, expecting .\.. or .=."),
]


def main():
    with open(sys.argv[1], encoding="utf-8") as f:
        rows = [l.rstrip("\n").split("\t") for l in f if l.strip()]
    for piece, sig, detail in rows:
        group = next((g for g, rx in RULES
                      if re.search(rx, sig) or re.search(rx, detail)), "other")
        print(f"{piece}\t{group}\t{sig}")


main()
