# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Notes of MIDI files: python3 midi.py OUT.json FILE...

Each note is (track, channel, pitch, onset, length, velocity) in ticks.
"""

import hashlib
import json
import struct
import sys


def varlen(data, p):
    v = 0
    while True:
        b = data[p]
        p += 1
        v = (v << 7) | (b & 0x7F)
        if not b & 0x80:
            return v, p


def notes(path):
    data = open(path, "rb").read()
    if data[:4] != b"MThd":
        return None
    hlen = struct.unpack(">I", data[4:8])[0]
    _, ntrk, div = struct.unpack(">HHH", data[8:14])
    pos = 8 + hlen
    res, meta = [], []
    for t in range(ntrk):
        if data[pos:pos + 4] != b"MTrk":
            break
        tlen = struct.unpack(">I", data[pos + 4:pos + 8])[0]
        p, end = pos + 8, pos + 8 + tlen
        tick, status, on = 0, 0, {}
        while p < end:
            v, p = varlen(data, p)
            tick += v
            b = data[p]
            if b & 0x80:
                status = b
                p += 1
            if status == 0xFF:
                kind = data[p]
                p += 1
                ln, p = varlen(data, p)
                if kind in (0x51, 0x58, 0x59):
                    meta.append((t, tick, kind, data[p:p + ln].hex()))
                p += ln
            elif status in (0xF0, 0xF7):
                ln, p = varlen(data, p)
                p += ln
            else:
                hi, ch = status & 0xF0, status & 0x0F
                n = 1 if hi in (0xC0, 0xD0) else 2
                args = data[p:p + n]
                p += n
                if hi == 0x90 and args[1] > 0:
                    on.setdefault((ch, args[0]), []).append((tick, args[1]))
                elif hi == 0x80 or (hi == 0x90 and args[1] == 0):
                    lst = on.get((ch, args[0]))
                    if lst:
                        st, vel = lst.pop(0)
                        res.append((t, ch, args[0], st, tick - st, vel))
        pos = end
    return {"division": div, "notes": sorted(res), "meta": meta}


out = {}
for f in sys.argv[2:]:
    n = notes(f)
    if n is None:
        continue
    pitch_time = sorted((t, p, s, ln) for t, c, p, s, ln, v in n["notes"])
    out[f.split("/")[-1]] = {
        "md5": hashlib.md5(open(f, "rb").read()).hexdigest(),
        "count": len(pitch_time),
        "notes_sha": hashlib.sha1(repr(pitch_time).encode()).hexdigest()[:16],
        "notes": n["notes"],
        "meta": n["meta"],
    }
json.dump(out, open(sys.argv[1], "w"))
