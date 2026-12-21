# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Full comparison of MIDI files: per track, onset, pitch, length, velocity
import sys, os, zipfile, io
from fractions import Fraction
from collections import Counter, defaultdict

def varlen(d, i):
    v = 0
    while True:
        b = d[i]; i += 1
        v = (v << 7) | (b & 0x7F)
        if not b & 0x80:
            return v, i

def parse(data):
    division = int.from_bytes(data[12:14], "big")
    i = 8 + int.from_bytes(data[4:8], "big")
    tracks = []
    tempos = []
    while i + 8 <= len(data):
        kind = data[i:i+4]; size = int.from_bytes(data[i+4:i+8], "big"); end = i + 8 + size
        if kind == b"MTrk":
            j = i + 8; tick = 0; status = 0
            on = defaultdict(list); notes = []
            while j < end:
                dt, j = varlen(data, j); tick += dt
                b = data[j]
                if b == 0xFF:
                    t = data[j+1]
                    ln, k = varlen(data, j + 2)
                    if t == 0x51:
                        tempos.append((tick, int.from_bytes(data[k:k+ln], "big")))
                    j = k + ln; continue
                if b in (0xF0, 0xF7):
                    ln, j = varlen(data, j + 1); j += ln; continue
                if b & 0x80:
                    status = b; j += 1
                k = status & 0xF0; ch = status & 0x0F
                if k in (0xC0, 0xD0):
                    j += 1; continue
                a, v = data[j], data[j+1]; j += 2
                if k == 0x90 and v > 0:
                    on[(ch, a)].append((tick, v))
                elif k == 0x80 or (k == 0x90 and v == 0):
                    if on[(ch, a)]:
                        t0, v0 = on[(ch, a)].pop(0)
                        notes.append((Fraction(t0, division), a, Fraction(tick - t0, division), v0))
            for (ch, a), lst in on.items():
                for t0, v0 in lst:
                    notes.append((Fraction(t0, division), a, None, v0))
            tracks.append(sorted(notes, key=lambda n: (n[0], n[1], n[2] or 0, n[3])))
        i = end
    return tracks, tempos

def load(root):
    files = {}
    for dp, dn, fn in os.walk(root):
        for f in fn:
            p = os.path.join(dp, f)
            rel = os.path.relpath(p, root)
            if f.endswith((".mid", ".midi")):
                files[rel] = open(p, "rb").read()
            elif f.endswith("-mids.zip"):
                z = zipfile.ZipFile(p)
                for n in z.namelist():
                    if n.endswith((".mid", ".midi")):
                        files[os.path.join(os.path.dirname(rel), n)] = z.read(n)
    return files

old, new = load(sys.argv[1]), load(sys.argv[2])
print(f"{len(old)} old files, {len(new)} new files")
for k in sorted(set(old) | set(new)):
    if k not in old or k not in new:
        print(f"{k}: only in {'new' if k in new else 'old'}"); continue
    if old[k] == new[k]:
        continue
    to, tpo = parse(old[k]); tn, tpn = parse(new[k])
    msgs = []
    if tpo != tpn: msgs.append("tempo events differ")
    if len(to) != len(tn): msgs.append(f"tracks {len(to)} -> {len(tn)}")
    for ti, (a, b) in enumerate(zip(to, tn)):
        ca, cb = Counter(a), Counter(b)
        if ca == cb: continue
        oa, ob = sorted((ca - cb).elements(), key=str), sorted((cb - ca).elements(), key=str)
        # match by onset+pitch
        ka = defaultdict(list); [ka[(n[0], n[1])].append(n) for n in oa]
        vel, ln, other = [], [], []
        for n in ob:
            m = ka.get((n[0], n[1]))
            if m:
                o = m.pop(0)
                if o[2] == n[2]: vel.append((o, n))
                elif o[3] == n[3]: ln.append((o, n))
                else: other.append((o, n))
            else:
                other.append((None, n))
        rest = [n for v in ka.values() for n in v]
        msgs.append(f"track {ti}: {len(vel)} velocity, {len(ln)} length, {len(other)} other changes, {len(rest)} only old")
        for o, n in vel[:100000]: msgs.append(f"    vel q{float(n[0]):g} p{n[1]} {o[3]}->{n[3]}")
        for o, n in ln[:100000]: msgs.append(f"    len q{float(n[0]):g} p{n[1]} {o[2]}->{n[2]}")
        for o, n in other[:20]: msgs.append(f"    other {o} -> {n}")
        for n in rest[:20]: msgs.append(f"    only old {n}")
    if not msgs: msgs.append("bytes differ, same notes, lengths, velocities, tempos")
    print(f"{k}:"); [print("  " + m) for m in msgs]
