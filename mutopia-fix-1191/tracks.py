#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Notes of each track of a standard MIDI file.

Usage: tracks.py FILE

Prints, for each track counted from 1 in file order, its name, its number
of notes, and its notes as ONSET:PITCH, the onset in quarter notes.
"""

import sys
from fractions import Fraction


def read_varlen(data, i):
    value = 0
    while True:
        byte = data[i]
        i += 1
        value = (value << 7) | (byte & 0x7F)
        if not byte & 0x80:
            return value, i


def main(path):
    data = open(path, "rb").read()
    length = int.from_bytes(data[4:8], "big")
    division = int.from_bytes(data[12:14], "big")
    i = 8 + length
    number = 0
    while i + 8 <= len(data):
        kind = data[i:i + 4]
        size = int.from_bytes(data[i + 4:i + 8], "big")
        end = i + 8 + size
        if kind == b"MTrk":
            number += 1
            j, tick, status, name, notes = i + 8, 0, 0, "", []
            while j < end:
                delta, j = read_varlen(data, j)
                tick += delta
                byte = data[j]
                if byte == 0xFF:
                    meta = data[j + 1]
                    n, k = read_varlen(data, j + 2)
                    if meta == 0x03:
                        name = data[k:k + n].decode("latin-1")
                    j = k + n
                    continue
                if byte in (0xF0, 0xF7):
                    n, k = read_varlen(data, j + 1)
                    j = k + n
                    continue
                if byte & 0x80:
                    status = byte
                    j += 1
                if status & 0xF0 in (0xC0, 0xD0):
                    j += 1
                    continue
                first, second = data[j], data[j + 1]
                j += 2
                if status & 0xF0 == 0x90 and second > 0:
                    notes.append(f"{Fraction(tick, division)}:{first}")
            print(f"{path} track {number} name={name!r} notes={len(notes)} {' '.join(notes)}")
        i = end


if __name__ == "__main__":
    main(sys.argv[1])
