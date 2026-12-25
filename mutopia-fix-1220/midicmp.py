# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: midicmp.py OLDDIR MIDI.tsv
#
# Compares the note events of the MIDI files that the old site published,
# the .mid files of OLDDIR, with those of the new engraving, the rows of
# MIDI.tsv that measure.py writes, file by file, matched by the name of
# the file.  Times are in quarter notes.  For each file it prints the
# notes in each, the (onset, pitch) pairs only in one of them, then the
# notes of the same onset and pitch whose length differs, with the bar
# number of each in 4/4 counted from 1.
import sys
import os
import io
import csv
import zipfile
import collections
from fractions import Fraction
import mido


def old_notes(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    tpq = mf.ticks_per_beat
    out = []
    for ti, tr in enumerate(mf.tracks):
        t = 0
        on = collections.defaultdict(list)
        for msg in tr:
            t += msg.time
            if msg.type == "note_on" and msg.velocity > 0:
                on[(msg.channel, msg.note)].append(t)
            elif msg.type in ("note_off", "note_on"):
                q = on.get((msg.channel, msg.note))
                if q:
                    s = q.pop(0)
                    out.append((ti, msg.note, Fraction(s, tpq), Fraction(t - s, tpq)))
    return out


def main():
    olddir, tsv = sys.argv[1], sys.argv[2]
    old = {}
    for f in sorted(os.listdir(olddir)):
        p = os.path.join(olddir, f)
        if f.endswith(".mid"):
            old[f] = old_notes(open(p, "rb").read())
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in z.namelist():
                    if m.endswith(".mid"):
                        old[os.path.basename(m)] = old_notes(z.read(m))
    new = collections.defaultdict(list)
    for r in csv.DictReader(open(tsv), delimiter="\t"):
        if r["tpq"] == "ERROR":
            continue
        name = os.path.basename(r["key"])
        tpq = int(r["tpq"])
        on, off = int(r["on"]), int(r["off"])
        new[name].append((int(r["track"]), int(r["note"]), Fraction(on, tpq), Fraction(off - on, tpq)))
    for name in sorted(set(old) | set(new)):
        a, b = old.get(name), new.get(name)
        if a is None or b is None:
            print(f"{name}: only {'new' if a is None else 'old'}")
            continue
        ka = collections.Counter((n[2], n[1]) for n in a)
        kb = collections.Counter((n[2], n[1]) for n in b)
        print(f"{name}: old {len(a)} notes, new {len(b)} notes, tracks old {sorted(set(n[0] for n in a))} new {sorted(set(n[0] for n in b))}")
        bar = lambda t: int(t // 4) + 1
        for (t, p), c in sorted((ka - kb).items()):
            print(f"  only old: bar {bar(t)} onset {t} ({float(t)}) pitch {p} x{c}")
        for (t, p), c in sorted((kb - ka).items()):
            print(f"  only new: bar {bar(t)} onset {t} ({float(t)}) pitch {p} x{c}")
        da = collections.defaultdict(list)
        db = collections.defaultdict(list)
        for n in a:
            da[(n[2], n[1])].append(n[3])
        for n in b:
            db[(n[2], n[1])].append(n[3])
        diffs = []
        for k in sorted(set(da) & set(db)):
            la, lb = sorted(da[k]), sorted(db[k])
            if la != lb:
                diffs.append((k, la, lb))
        print(f"  same onset and pitch, different length: {len(diffs)}")
        for (t, p), la, lb in diffs:
            print(f"    bar {bar(t)} onset {t} pitch {p}: old {[str(x) for x in la]} new {[str(x) for x in lb]}")


if __name__ == "__main__":
    main()
