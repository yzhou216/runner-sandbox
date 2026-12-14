#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Notes of standard MIDI files, to compare two engravings of a piece.

Usage:
  midi-notes.py FILE              print "ONSET PITCH" per note, sorted
  midi-notes.py OLD NEW           compare the notes of two files

ONSET is the time of the note in quarter notes from the start, as a
fraction, and PITCH its MIDI key number.  Tracks, channels, velocities,
durations, and tempo are ignored, so two files compare equal when they
play the same pitches at the same beats.  The comparison prints the
number of notes of each file, the notes that only one of them has, and
whether every difference is the same note an octave or more away.  It
exits with status 0 when the notes are the same and 1 otherwise.

No module outside the standard library is needed.
"""

import sys
from collections import Counter
from fractions import Fraction


def read_varlen(data, i):
    value = 0
    while True:
        byte = data[i]
        i += 1
        value = (value << 7) | (byte & 0x7F)
        if not byte & 0x80:
            return value, i


def notes(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"MThd":
        raise SystemExit(f"{path}: not a standard MIDI file")
    length = int.from_bytes(data[4:8], "big")
    division = int.from_bytes(data[12:14], "big")
    if division & 0x8000:
        raise SystemExit(f"{path}: SMPTE time division is not supported")
    result = Counter()
    i = 8 + length
    while i + 8 <= len(data):
        kind = data[i : i + 4]
        size = int.from_bytes(data[i + 4 : i + 8], "big")
        end = i + 8 + size
        if kind == b"MTrk":
            j = i + 8
            tick = 0
            status = 0
            while j < end:
                delta, j = read_varlen(data, j)
                tick += delta
                byte = data[j]
                if byte == 0xFF:
                    length_meta, j = read_varlen(data, j + 2)
                    j += length_meta
                    continue
                if byte in (0xF0, 0xF7):
                    length_sysex, j = read_varlen(data, j + 1)
                    j += length_sysex
                    continue
                if byte & 0x80:
                    status = byte
                    j += 1
                kind_of = status & 0xF0
                if kind_of in (0xC0, 0xD0):
                    j += 1
                    continue
                first, second = data[j], data[j + 1]
                j += 2
                if kind_of == 0x90 and second > 0:
                    result[(Fraction(tick, division), first)] += 1
        i = end
    return result


def show(note):
    onset, pitch = note
    return f"{onset} {pitch}"


def main(argv):
    if len(argv) == 2:
        for note in sorted(notes(argv[1]).elements()):
            print(show(note))
        return 0
    if len(argv) != 3:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    old, new = notes(argv[1]), notes(argv[2])
    only_old = old - new
    only_new = new - old
    print(f"notes: {sum(old.values())} in {argv[1]}, {sum(new.values())} in {argv[2]}")
    if not only_old and not only_new:
        print("same notes")
        return 0
    print(f"only in {argv[1]}: {sum(only_old.values())}, only in {argv[2]}: {sum(only_new.values())}")
    by_onset_old = Counter(onset for (onset, _), n in only_old.items() for _ in range(n))
    by_onset_new = Counter(onset for (onset, _), n in only_new.items() for _ in range(n))
    if by_onset_old == by_onset_new:
        shifts = Counter()
        for onset in by_onset_old:
            a = sorted(p for (o, p) in only_old.elements() if o == onset)
            b = sorted(p for (o, p) in only_new.elements() if o == onset)
            shifts.update(y - x for x, y in zip(a, b))
        if all(s % 12 == 0 for s in shifts):
            print("every difference is the same note in another octave: "
                  + ", ".join(f"{s:+d} x{n}" for s, n in sorted(shifts.items())))
    for label, diff in ((argv[1], only_old), (argv[2], only_new)):
        shown = sorted(diff.elements())[:20]
        print(f"first notes only in {label}: " + "; ".join(show(n) for n in shown))
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
