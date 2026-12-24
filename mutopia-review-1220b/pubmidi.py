# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: pubmidi.py HEADDIR PUBDIR OUT
#
# Compares each MIDI file of HEADDIR (the dist/ftp directory of a piece,
# zips included) with the file of the same name, without -lys/ or a piece
# directory, in PUBDIR (the published zip of the MIDI files): the notes as
# pitch and onset in quarter notes over all tracks, and the length of each
# note matched by pitch and onset.  Writes a summary and every difference
# to OUT.
import sys
import os
import io
import re
import zipfile
import collections
from fractions import Fraction
import mido


def mids(d):
    out = {}
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        if not os.path.isfile(p):
            continue
        data = open(p, "rb").read()
        if f.endswith(".zip"):
            with zipfile.ZipFile(io.BytesIO(data)) as z:
                for m in z.namelist():
                    if m.endswith((".mid", ".midi")):
                        out[norm(m)] = z.read(m)
        elif f.endswith((".mid", ".midi")):
            out[norm(f)] = data
    return out


def norm(m):
    m = os.path.basename(m)
    return re.sub(r"\.midi$", ".mid", m)


def notes(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    tpq = mf.ticks_per_beat
    rows = []
    progs = []
    for ti, tr in enumerate(mf.tracks):
        t = 0
        on = collections.defaultdict(list)
        for msg in tr:
            t += msg.time
            if msg.type == "program_change":
                progs.append((ti, msg.channel, msg.program, Fraction(t, tpq)))
            if msg.type == "note_on" and msg.velocity > 0:
                on[(msg.channel, msg.note)].append(t)
            elif msg.type in ("note_off", "note_on"):
                q = on.get((msg.channel, msg.note))
                if q:
                    s = q.pop(0)
                    rows.append((msg.note, Fraction(s, tpq), Fraction(t - s, tpq)))
    return sorted(rows), progs


def main():
    head, pub, out = sys.argv[1:4]
    H, P = mids(head), mids(pub)
    with open(out, "w") as f:
        print("head files:", sorted(H), file=f)
        print("published files:", sorted(P), file=f)
        for k in sorted(set(H) | set(P)):
            if k not in H or k not in P:
                print(f"== {k}: only in {'head' if k in H else 'published'}", file=f)
                continue
            hn, hp = notes(H[k])
            pn, pp = notes(P[k])
            hc = collections.Counter((n, o) for n, o, _ in hn)
            pc = collections.Counter((n, o) for n, o, _ in pn)
            print(f"== {k}: head {len(hn)} notes, published {len(pn)} notes, pitch/onset diff {sum(((hc - pc) + (pc - hc)).values())}", file=f)
            print(f"   programs head {hp}", file=f)
            print(f"   programs published {pp}", file=f)
            for (n, o), c in sorted((hc - pc).items(), key=lambda x: x[0][1]):
                print(f"   only head: note {n} onset {o} x{c}", file=f)
            for (n, o), c in sorted((pc - hc).items(), key=lambda x: x[0][1]):
                print(f"   only published: note {n} onset {o} x{c}", file=f)
            hd = collections.defaultdict(list)
            pd = collections.defaultdict(list)
            for n, o, d in hn:
                hd[(n, o)].append(d)
            for n, o, d in pn:
                pd[(n, o)].append(d)
            ndiff = 0
            for key in sorted(set(hd) & set(pd), key=lambda x: x[1]):
                a, b = sorted(hd[key]), sorted(pd[key])
                if a != b:
                    ndiff += 1
                    print(f"   length differs: note {key[0]} onset {key[1]} ({float(key[1]):.3f}) head {[str(x) for x in a]} published {[str(x) for x in b]}", file=f)
            print(f"   lengths differ for {ndiff} pitch/onset pairs", file=f)


if __name__ == "__main__":
    main()
