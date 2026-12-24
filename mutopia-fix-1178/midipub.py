# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: midipub.py NEWDIR PUBDIR OUT
#
# Compares each MIDI file of NEWDIR (the dist/ftp directory of a piece,
# zip members included) with the published MIDI file of the same base
# name in PUBDIR (the files of mutopiaproject.org, zip members included).
# Notes are compared over all tracks by pitch and onset in quarter notes,
# and also with their duration.  Writes OUT/midipub.txt and the notes only
# in one file to OUT/midipub-diff.tsv.
import sys
import os
import io
import zipfile
import collections
from fractions import Fraction
import mido


def mids(d):
    out = {}
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        if f.endswith((".mid", ".midi")):
            out[os.path.basename(f)] = open(p, "rb").read()
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in z.namelist():
                    if m.endswith((".mid", ".midi")):
                        out[os.path.basename(m)] = z.read(m)
    return out


def notes(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    tpq = mf.ticks_per_beat
    rows = []
    for tr in mf.tracks:
        t = 0
        on = collections.defaultdict(list)
        for msg in tr:
            t += msg.time
            if msg.type == "note_on" and msg.velocity > 0:
                on[msg.note].append(t)
            elif msg.type in ("note_off", "note_on"):
                if on.get(msg.note):
                    s = on[msg.note].pop(0)
                    rows.append((msg.note, Fraction(s, tpq).limit_denominator(3840), Fraction(t - s, tpq).limit_denominator(3840)))
        for n, q in on.items():
            for s in q:
                rows.append((n, Fraction(s, tpq).limit_denominator(3840), Fraction(-1)))
    return rows


def main():
    new, pub, out = sys.argv[1:4]
    os.makedirs(out, exist_ok=True)
    N, P = mids(new), mids(pub) if os.path.isdir(pub) else {}
    S = open(os.path.join(out, "midipub.txt"), "w")
    D = open(os.path.join(out, "midipub-diff.tsv"), "w")
    print("file\tside\tpitch\tonset_q\tdur_q", file=D)
    print(f"new: {sorted(N)}", file=S)
    print(f"published: {sorted(P)}", file=S)
    for k in sorted(set(N) | set(P)):
        if k not in N or k not in P:
            print(f"{k}: only {'new' if k in N else 'published'}", file=S)
            continue
        a, b = notes(P[k]), notes(N[k])
        A = collections.Counter((n, o) for n, o, _ in a)
        B = collections.Counter((n, o) for n, o, _ in b)
        Ad, Bd = collections.Counter(a), collections.Counter(b)
        po, no = A - B, B - A
        pd, nd = Ad - Bd, Bd - Ad
        verdict = "same" if not po and not no else "DIFFER"
        print(f"{k}: {verdict} published {len(a)} new {len(b)}; pitch+onset only published {sum(po.values())} only new {sum(no.values())}; with duration only published {sum(pd.values())} only new {sum(nd.values())}", file=S)
        for side, c in (("published", pd), ("new", nd)):
            for (n, o, d), m in sorted(c.items(), key=lambda x: (x[0][1], x[0][0])):
                for _ in range(m):
                    print(k, side, n, float(o), float(d), sep="\t", file=D)
    S.close()
    D.close()


if __name__ == "__main__":
    main()
