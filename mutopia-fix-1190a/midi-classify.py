#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Classify the differences between the notes of two MIDI files.

Usage: midi-classify.py PUBLISHED NEW

Uses notes() of midi-notes.py.  Each note that only one file has is put
in one class:

  doubled    NEW has the same pitch at the same onset more often (or
             fewer times) than PUBLISHED, as when two voices sound one
             pitch together
  shifted    a note of the same pitch in the other file is within a
             quarter note, as for grace notes and ornaments
  octave     a note at the same onset in the other file is a whole number
             of octaves away
  other      none of these

It prints the count of each class and the first notes of each.
"""

import importlib.util
import pathlib
import sys
from collections import Counter
from fractions import Fraction

spec = importlib.util.spec_from_file_location(
    "midi_notes", pathlib.Path(__file__).with_name("midi-notes.py"))
midi_notes = importlib.util.module_from_spec(spec)
spec.loader.exec_module(midi_notes)


def classify(a, b):
    only_a, only_b = a - b, b - a
    classes = {k: Counter() for k in ("doubled", "shifted", "octave", "other")}
    rest_a, rest_b = Counter(), Counter()
    for side, only, other, rest in (("pub", only_a, b, rest_a), ("new", only_b, a, rest_b)):
        for note, n in only.items():
            if other[note]:
                classes["doubled"][(side,) + note] += n
            else:
                rest[note] += n
    # Pair the rest by pitch and nearest onset, then by onset and octave
    for (o, p), n in sorted(rest_a.items()):
        for _ in range(n):
            near = [(abs(o2 - o), o2) for (o2, p2), m in rest_b.items() if m and p2 == p and abs(o2 - o) <= 1]
            if near:
                _, o2 = min(near)
                rest_b[(o2, p)] -= 1
                classes["shifted"][("pub", o, p, o2 - o)] += 1
                continue
            octs = [(p2) for (o2, p2), m in rest_b.items() if m and o2 == o and (p2 - p) % 12 == 0]
            if octs:
                p2 = octs[0]
                rest_b[(o, p2)] -= 1
                classes["octave"][("pub", o, p, p2 - p)] += 1
                continue
            classes["other"][("pub", o, p)] += 1
    for (o, p), n in rest_b.items():
        if n > 0:
            classes["other"][("new", o, p)] += n
    return classes


def main(argv):
    a, b = midi_notes.notes(argv[1]), midi_notes.notes(argv[2])
    if a == b:
        print("same notes")
        return 0
    classes = classify(a, b)
    for k, c in classes.items():
        total = sum(c.values())
        if total:
            first = sorted(c.elements(), key=lambda x: x[1])[:12]
            print(f"{k}: {total}: " + "; ".join(" ".join(str(y) for y in x) for x in first))
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
