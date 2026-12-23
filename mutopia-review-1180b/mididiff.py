# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare two standard MIDI files event by event.

Usage: mididiff.py OLD NEW

Notes are matched by onset and key, in quarter notes from the start.
For matched notes the duration and the velocity are compared.  Tempo,
time and key signatures, markers, texts, lyrics, program changes, and
controller events are compared as multisets of (kind, onset, value).
The bar of an onset is counted from the time signatures of the file,
from bar 1 at onset 0, without regard to an upbeat.  Exits 0 when the
files have the same events, 1 otherwise.
"""
import sys
from collections import Counter, defaultdict
from fractions import Fraction as F


def varlen(d, i):
    v = 0
    while True:
        b = d[i]; i += 1
        v = (v << 7) | (b & 0x7F)
        if not b & 0x80:
            return v, i


def read(path):
    d = open(path, 'rb').read()
    assert d[:4] == b'MThd', path
    hl = int.from_bytes(d[4:8], 'big')
    div = int.from_bytes(d[12:14], 'big')
    notes, other = [], []
    i = 8 + hl
    tr = 0
    while i + 8 <= len(d):
        kind, size = d[i:i + 4], int.from_bytes(d[i + 4:i + 8], 'big')
        end = i + 8 + size
        if kind == b'MTrk':
            j, t, st = i + 8, 0, 0
            on = defaultdict(list)
            while j < end:
                dt, j = varlen(d, j)
                t += dt
                q = F(t, div)
                b = d[j]
                if b == 0xFF:
                    typ = d[j + 1]
                    ln, j = varlen(d, j + 2)
                    data = d[j:j + ln]; j += ln
                    if typ == 0x51:
                        other.append(('tempo', q, int.from_bytes(data, 'big')))
                    elif typ == 0x58:
                        other.append(('timesig', q, (data[0], 2 ** data[1])))
                    elif typ == 0x59:
                        other.append(('keysig', q, (int.from_bytes(data[:1], 'big', signed=True), data[1])))
                    elif typ in (1, 3, 4, 5, 6, 7):
                        other.append(({1: 'text', 3: 'name', 4: 'instr', 5: 'lyric', 6: 'marker', 7: 'cue'}[typ], q, data.decode('utf-8', 'replace')))
                    continue
                if b in (0xF0, 0xF7):
                    ln, j = varlen(d, j + 1); j += ln
                    continue
                if b & 0x80:
                    st = b; j += 1
                k, ch = st & 0xF0, st & 0x0F
                if k in (0xC0, 0xD0):
                    if k == 0xC0:
                        other.append(('program', q, (ch, d[j])))
                    j += 1
                    continue
                a, v = d[j], d[j + 1]; j += 2
                if k == 0x90 and v > 0:
                    on[(ch, a)].append((t, v))
                elif k == 0x80 or (k == 0x90 and v == 0):
                    if on[(ch, a)]:
                        t0, v0 = on[(ch, a)].pop(0)
                        notes.append((F(t0, div), a, F(t - t0, div), v0, ch, tr))
                elif k == 0xB0:
                    other.append(('cc', q, (ch, a, v)))
                elif k == 0xE0:
                    other.append(('bend', q, (ch, a, v)))
            for (ch, a), lst in on.items():
                for t0, v0 in lst:
                    notes.append((F(t0, div), a, None, v0, ch, tr))
            tr += 1
        i = end
    return notes, other


def bars(other):
    sigs = sorted((q, v) for k, q, v in other if k == 'timesig')
    def bar(q):
        n, last, length, b = 1, F(0), F(4), F(0)
        for sq, (num, den) in sigs:
            if sq > q:
                break
            b += (sq - last) / length
            last, length = sq, F(4 * num, den)
        b += (q - last) / length
        return f'{int(b) + 1}+{(b - int(b)) * length}'
    return bar


def show(q):
    return str(q) if q is not None else '-'


def main(old, new):
    n0, o0 = read(old)
    n1, o1 = read(new)
    bar = bars(o1)
    print(f'notes: {len(n0)} old, {len(n1)} new')
    k0 = Counter((n[0], n[1]) for n in n0)
    k1 = Counter((n[0], n[1]) for n in n1)
    only0, only1 = k0 - k1, k1 - k0
    print(f'onset+key: {sum(only0.values())} only old, {sum(only1.values())} only new')
    for (q, a), c in sorted(only0.items())[:60]:
        print(f'  only old: bar {bar(q)} onset {q} key {a} x{c}')
    for (q, a), c in sorted(only1.items())[:60]:
        print(f'  only new: bar {bar(q)} onset {q} key {a} x{c}')
    g0, g1 = defaultdict(list), defaultdict(list)
    for n in n0:
        g0[(n[0], n[1])].append(n)
    for n in n1:
        g1[(n[0], n[1])].append(n)
    dd, vd = [], []
    for key in sorted(set(g0) & set(g1)):
        a = sorted((x[2] or F(-1)) for x in g0[key]); b = sorted((x[2] or F(-1)) for x in g1[key])
        if a != b:
            dd.append((key, a, b))
        a = sorted(x[3] for x in g0[key]); b = sorted(x[3] for x in g1[key])
        if a != b:
            vd.append((key, a, b))
    print(f'duration differs: {len(dd)} onset+key groups')
    for (q, k), a, b in dd[:80]:
        print(f'  dur: bar {bar(q)} onset {q} key {k}: {[str(x) for x in a]} -> {[str(x) for x in b]}')
    print(f'velocity differs: {len(vd)} onset+key groups')
    for (q, k), a, b in vd[:120]:
        print(f'  vel: bar {bar(q)} onset {q} key {k}: {a} -> {b}')
    c0 = Counter((k, q, str(v)) for k, q, v in o0 if k != 'name')
    c1 = Counter((k, q, str(v)) for k, q, v in o1 if k != 'name')
    x0, x1 = c0 - c1, c1 - c0
    print(f'other events: {sum(x0.values())} only old, {sum(x1.values())} only new')
    for (k, q, v), c in sorted(x0.items(), key=lambda e: (e[0][1], e[0][0]))[:80]:
        print(f'  only old: {k} bar {bar(q)} onset {q} {v} x{c}')
    for (k, q, v), c in sorted(x1.items(), key=lambda e: (e[0][1], e[0][0]))[:80]:
        print(f'  only new: {k} bar {bar(q)} onset {q} {v} x{c}')
    same = not (only0 or only1 or dd or vd or x0 or x1)
    print('SAME' if same else 'DIFFERENT')
    return 0 if same else 1


sys.exit(main(sys.argv[1], sys.argv[2]))
