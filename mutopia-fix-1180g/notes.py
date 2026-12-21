#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Note events of a standard MIDI file, for a comparison of two builds.

Usage: notes.py FILE DUMP

Writes to DUMP one line per note event, in the order of the file, as
"TRACK CHANNEL TICK on|off KEY VELOCITY", where a note-on event with
velocity 0 counts as off, and prints one summary line:
"ons=N offs=M division=D sha256=H", H being the hash of DUMP.  Two files
with the same summary have the same note events in every track.

No module outside the standard library is needed.
"""

import hashlib
import sys


def read_varlen(data, i):
    value = 0
    while True:
        byte = data[i]
        i += 1
        value = (value << 7) | (byte & 0x7F)
        if not byte & 0x80:
            return value, i


def events(data):
    if data[:4] != b"MThd":
        raise SystemExit("not a standard MIDI file")
    length = int.from_bytes(data[4:8], "big")
    division = int.from_bytes(data[12:14], "big")
    result = []
    i = 8 + length
    track = 0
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
                    size_meta, j = read_varlen(data, j + 2)
                    j += size_meta
                    continue
                if byte in (0xF0, 0xF7):
                    size_sysex, j = read_varlen(data, j + 1)
                    j += size_sysex
                    continue
                if byte & 0x80:
                    status = byte
                    j += 1
                kind_of = status & 0xF0
                channel = status & 0x0F
                if kind_of in (0xC0, 0xD0):
                    j += 1
                    continue
                first, second = data[j], data[j + 1]
                j += 2
                if kind_of == 0x90 and second > 0:
                    result.append((track, channel, tick, "on", first, second))
                elif kind_of in (0x80, 0x90):
                    result.append((track, channel, tick, "off", first, second))
            track += 1
        i = end
    return division, result


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    with open(sys.argv[1], "rb") as f:
        division, notes = events(f.read())
    text = "".join(" ".join(str(x) for x in note) + "\n" for note in notes)
    with open(sys.argv[2], "w", encoding="ascii") as f:
        f.write(text)
    ons = sum(1 for note in notes if note[3] == "on")
    digest = hashlib.sha256(text.encode("ascii")).hexdigest()
    print(f"ons={ons} offs={len(notes) - ons} division={division} sha256={digest}")


main()
