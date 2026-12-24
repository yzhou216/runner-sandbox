# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Notes of standard MIDI files, compared by track, channel, onset, pitch,
duration, and separately velocity.

  midinotes.py cmp A.mid B.mid      print SAME or the differences
"""
import sys
from collections import Counter


def varlen(b, i):
    v = 0
    while True:
        c = b[i]
        i += 1
        v = (v << 7) | (c & 0x7f)
        if not c & 0x80:
            return v, i


def notes(path):
    b = open(path, 'rb').read()
    assert b[:4] == b'MThd'
    hl = int.from_bytes(b[4:8], 'big')
    ntrk = int.from_bytes(b[10:12], 'big')
    div = int.from_bytes(b[12:14], 'big')
    i = 8 + hl
    out = []
    for t in range(ntrk):
        assert b[i:i + 4] == b'MTrk', (path, t)
        ln = int.from_bytes(b[i + 4:i + 8], 'big')
        j, end = i + 8, i + 8 + ln
        tick, status, on = 0, None, {}
        while j < end:
            d, j = varlen(b, j)
            tick += d
            c = b[j]
            if c & 0x80:
                status = c
                j += 1
            if status == 0xff:
                typ = b[j]
                l, j = varlen(b, j + 1)
                j += l
                status = None
                continue
            if status in (0xf0, 0xf7):
                l, j = varlen(b, j)
                j += l
                continue
            hi, ch = status & 0xf0, status & 0x0f
            if hi in (0xc0, 0xd0):
                j += 1
                continue
            d1, d2 = b[j], b[j + 1]
            j += 2
            if hi == 0x90 and d2 > 0:
                on.setdefault((ch, d1), []).append((tick, d2))
            elif hi == 0x80 or (hi == 0x90 and d2 == 0):
                if on.get((ch, d1)):
                    st, vel = on[(ch, d1)].pop(0)
                    out.append((t, ch, st, d1, tick - st, vel))
        i = end
    return div, out


def main():
    if sys.argv[1] == 'cmp':
        da, a = notes(sys.argv[2])
        db, b = notes(sys.argv[3])
        ka = Counter(n[:5] for n in a)
        kb = Counter(n[:5] for n in b)
        va = Counter(n for n in a)
        vb = Counter(n for n in b)
        if ka == kb and da == db:
            print(f'SAME notes ({len(a)})' + ('' if va == vb else ', velocities differ'))
        else:
            print(f'DIFFER: {len(a)} vs {len(b)} notes; only A {sum((ka - kb).values())}, only B {sum((kb - ka).values())}')
            for n in sorted(ka - kb)[:10]:
                print('  A', n)
            for n in sorted(kb - ka)[:10]:
                print('  B', n)


if __name__ == '__main__':
    main()
