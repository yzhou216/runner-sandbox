# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Notes of MIDI files: python3 midi.py OUT.json FILE..."""

import hashlib
import json
import struct
import sys


def notes(path):
    data = open(path, "rb").read()
    if data[:4] != b"MThd":
        return None
    hlen = struct.unpack(">I", data[4:8])[0]
    fmt, ntrk, div = struct.unpack(">HHH", data[8:14])
    pos = 8 + hlen
    res = []
    for t in range(ntrk):
        if data[pos:pos + 4] != b"MTrk":
            break
        tlen = struct.unpack(">I", data[pos + 4:pos + 8])[0]
        p, end = pos + 8, pos + 8 + tlen
        tick, status = 0, 0
        while p < end:
            v = 0
            while True:
                b = data[p]; p += 1
                v = (v << 7) | (b & 0x7F)
                if not b & 0x80:
                    break
            tick += v
            b = data[p]
            if b & 0x80:
                status = b; p += 1
            if status == 0xFF:
                p += 1
                ln = 0
                while True:
                    c = data[p]; p += 1
                    ln = (ln << 7) | (c & 0x7F)
                    if not c & 0x80:
                        break
                p += ln
            elif status in (0xF0, 0xF7):
                ln = 0
                while True:
                    c = data[p]; p += 1
                    ln = (ln << 7) | (c & 0x7F)
                    if not c & 0x80:
                        break
                p += ln
            else:
                hi = status & 0xF0
                n = 1 if hi in (0xC0, 0xD0) else 2
                args = data[p:p + n]; p += n
                if hi == 0x90 and args[1] > 0:
                    res.append((t, tick, status & 0x0F, args[0], args[1]))
        pos = end
    return {"division": div, "notes": res}


out = {}
for f in sys.argv[2:]:
    n = notes(f)
    if n is None:
        continue
    key = sorted((t, k, p) for t, k, c, p, v in n["notes"])
    out[f.split("/")[-1]] = {"md5": hashlib.md5(open(f, "rb").read()).hexdigest(),
                             "count": len(key),
                             "notes_sha": hashlib.sha1(repr(key).encode()).hexdigest()[:16],
                             "notes": key}
json.dump(out, open(sys.argv[1], "w"))
