#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Remove one kind of appearance code from BachJS/BWV599/bwv599/bwv599.ly.

Usage: bwv599-variants.py VARIANT[,VARIANT...] FILE

Edits FILE in place.  The variants:

  head          nothing
  extra-offset  the extra-offset overrides: \\ot, \\of, and their kin, and
                the overrides of Fingering and Script
  hshift        \\rshiftI, the force-hshift override of NoteColumn
  stems         \\stemUp, \\stemDown, and \\stemNeutral, also in \\halsup and
                \\halsdown
  ties          \\tieUp and \\tieDown, also in \\halsup and \\halsdown
  shift         \\shiftOn
  rests         the pitched rests, written as r, with the octave mark of the
                one note whose octave they set
  system-count  system-count = 3
  all           all of these

Each edit must match the number of times given, or the script fails.
"""

import re
import sys

EDITS = {
    "extra-offset": [
        (r"^o[tf]{1,2}m? = \{\\once \\override (TextScript|Fingering) #'extra-offset = #'\( 0 \. -?[12] \)\}\n", "", 8),
        (r"\\(?:ot|ott|otm|ottm|of|off|ofm|offm)\b ?", "", 10),
        (r"\\override Fingering #'extra-offset = #'\( 0 \. 0\.5 \) ", "", 1),
        (r"\\override Script #'extra-offset = #'\(0 \. 2\) ", "", 1),
    ],
    "hshift": [
        (r"^rshiftI = \{\n  \\once \\override NoteColumn #'force-hshift = #1\n\}\n", "", 1),
        (r"\\rshiftI ", "", 5),
    ],
    "stems": [
        (r"^  \\stem(?:Up|Down)\n", "", 2),
        (r"^ *\\stemDown\n", "", 1),
        (r"\\stem(?:Up|Down|Neutral) ?", "", 4),
    ],
    "ties": [
        (r"^  \\tie(?:Up|Down)\n", "", 2),
        (r"\\tie(?:Up|Down) ", "", 7),
    ],
    "shift": [
        (r"^ *\\shiftOn\n", "", 1),
        (r"\\shiftOn ", "", 2),
    ],
    "rests": [
        # The pitched rests before sold set its octave to the one below
        (r"re,4\\rest re16\\rest sold-4", "r4 r16 sold,-4", 1),
        (r"\b[a-z]+[,']*(\d+\.*)\\rest", r"r\1", 21),
    ],
    "system-count": [
        (r"^  system-count = 3\n", "", 1),
    ],
}
ORDER = ["extra-offset", "hshift", "stems", "ties", "shift", "rests", "system-count"]


def apply(text, name):
    for pattern, replacement, count in EDITS[name]:
        text, n = re.subn(pattern, replacement, text, flags=re.MULTILINE)
        if n != count:
            raise SystemExit(f"{name}: {pattern!r} matched {n} times, not {count}")
    return text


def main(argv):
    if len(argv) != 3:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    names = argv[1].split(",")
    if "all" in names:
        names = ORDER
    path = argv[2]
    with open(path, encoding="utf-8") as f:
        text = f.read()
    for name in names:
        if name != "head":
            text = apply(text, name)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
