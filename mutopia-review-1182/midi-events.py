#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Note events of two standard MIDI files, compared exactly.

Usage:
  midi-events.py OLD NEW

Each note-on and note-off event is taken as (track, tick, kind, channel,
key, velocity), with a note-on of velocity 0 counted as a note-off and
ticks counted from the start of its track.  The two files compare equal
when they have the same division and the same events, which also fixes
the duration and velocity of every note.  Prints the number of events of
each file and the first events that only one of them has.  Exits with
status 0 when the events are the same and 1 otherwise.
"""

import sys
from collections import Counter


def read_varlen(data, i):
    value = 0
    while True:
        byte = data[i]
        i += 1
        value = (value << 7) | (byte & 0x7F)
        if not byte & 0x80:
            return value, i


def events(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"MThd":
        raise SystemExit(f"{path}: not a standard MIDI file")
    length = int.from_bytes(data[4:8], "big")
    division = int.from_bytes(data[12:14], "big")
    result = Counter()
    track = 0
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
                    result[(track, tick, "on", status & 0x0F, first, second)] += 1
                elif kind_of == 0x80 or kind_of == 0x90:
                    result[(track, tick, "off", status & 0x0F, first, 0)] += 1
            track += 1
        i = end
    return division, result


def main(argv):
    if len(argv) != 3:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    (div_old, old), (div_new, new) = events(argv[1]), events(argv[2])
    print(f"division: {div_old} in {argv[1]}, {div_new} in {argv[2]}")
    print(f"note events: {sum(old.values())} in {argv[1]}, {sum(new.values())} in {argv[2]}")
    only_old, only_new = old - new, new - old
    if div_old == div_new and not only_old and not only_new:
        print("same note events")
        return 0
    for label, diff in ((argv[1], only_old), (argv[2], only_new)):
        shown = sorted(diff.elements())[:20]
        print(f"{sum(diff.values())} events only in {label}, first: {shown}")
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
