#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""List the notes that only one of two MIDI files has, with their track.

Usage: midi-tracks.py OLD NEW
Prints "old|new TRACK ONSET PITCH DURATION" per differing note, where
TRACK is the track number and the track name, onset and duration are in
quarter notes.
"""

import sys
from collections import Counter
from fractions import Fraction


def varlen(data, i):
    value = 0
    while True:
        b = data[i]
        i += 1
        value = (value << 7) | (b & 0x7F)
        if not b & 0x80:
            return value, i


def notes(path):
    data = open(path, "rb").read()
    length = int.from_bytes(data[4:8], "big")
    division = int.from_bytes(data[12:14], "big")
    out = []
    i = 8 + length
    track = 0
    while i + 8 <= len(data):
        kind = data[i:i + 4]
        size = int.from_bytes(data[i + 4:i + 8], "big")
        end = i + 8 + size
        if kind == b"MTrk":
            track += 1
            name = ""
            j = i + 8
            tick = 0
            status = 0
            on = {}
            while j < end:
                delta, j = varlen(data, j)
                tick += delta
                b = data[j]
                if b == 0xFF:
                    mtype = data[j + 1]
                    ln, k = varlen(data, j + 2)
                    if mtype == 3:
                        name = data[k:k + ln].decode("latin-1")
                    j = k + ln
                    continue
                if b in (0xF0, 0xF7):
                    ln, j = varlen(data, j + 1)
                    j += ln
                    continue
                if b & 0x80:
                    status = b
                    j += 1
                k = status & 0xF0
                if k in (0xC0, 0xD0):
                    j += 1
                    continue
                p, v = data[j], data[j + 1]
                j += 2
                if k == 0x90 and v > 0:
                    on.setdefault(p, []).append(tick)
                elif k == 0x80 or (k == 0x90 and v == 0):
                    if on.get(p):
                        start = on[p].pop(0)
                        out.append((f"{track}:{name}", Fraction(start, division), p, Fraction(tick - start, division)))
        i = end
    return out


def main():
    old, new = notes(sys.argv[1]), notes(sys.argv[2])
    key = lambda n: (n[1], n[2])
    co, cn = Counter(map(key, old)), Counter(map(key, new))
    only_old, only_new = co - cn, cn - co
    for label, lst, only in (("old", old, only_old), ("new", new, only_new)):
        left = Counter(only)
        for n in sorted(lst, key=lambda n: (n[1], n[2])):
            if left[key(n)] > 0:
                left[key(n)] -= 1
                print(label, n[0], n[1], n[2], n[3])


if __name__ == "__main__":
    main()
