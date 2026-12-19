# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# midi-end.py FILE...: for each track of each standard MIDI file, the
# number of note-on events, the time of the last note-off, and the time of
# the end of the track, in quarter notes from the start
import sys
from fractions import Fraction


def varlen(data, i):
    value = 0
    while True:
        byte = data[i]
        i += 1
        value = (value << 7) | (byte & 0x7F)
        if not byte & 0x80:
            return value, i


for path in sys.argv[1:]:
    data = open(path, "rb").read()
    division = int.from_bytes(data[12:14], "big")
    i = 14
    track = 0
    while i < len(data):
        length = int.from_bytes(data[i + 4:i + 8], "big")
        j, end, t, status = i + 8, i + 8 + length, 0, 0
        notes, last_off, eot = 0, None, None
        while j < end:
            delta, j = varlen(data, j)
            t += delta
            if data[j] & 0x80:
                status = data[j]
                j += 1
            if status == 0xFF:
                kind = data[j]
                size, j = varlen(data, j + 1)
                if kind == 0x2F:
                    eot = t
                j += size
            elif status in (0xF0, 0xF7):
                size, j = varlen(data, j)
                j += size
            else:
                high = status & 0xF0
                n = 1 if high in (0xC0, 0xD0) else 2
                if high == 0x90 and data[j + 1] > 0:
                    notes += 1
                elif high == 0x80 or (high == 0x90 and data[j + 1] == 0):
                    last_off = t
                j += n
        q = lambda x: "-" if x is None else str(Fraction(x, division))
        print(f"{path}\ttrack {track}\tnotes={notes}\tlast-off={q(last_off)}\tend={q(eot)}")
        track += 1
        i = end
