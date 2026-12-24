# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: midicmp.py OLD.zip NEWDIR
#
# Compares the MIDI files of the zip file of the old site with those of an
# engraved piece (NEWDIR, the dist/ftp directory, whose MIDI files may lie
# in a zip file too), matched by file name.  For each file, prints the
# number of notes, the notes (channel ignored, pitch and onset in quarter
# notes) only in one of them, and the notes whose lengths differ, with the
# onset as bar and beat for 2/2 or 3/8 left to the reader.
import sys
import os
import io
import zipfile
import collections
from fractions import Fraction
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mido


def notes(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    tpq = mf.ticks_per_beat
    out = []
    for ti, tr in enumerate(mf.tracks):
        t = 0
        on = collections.defaultdict(list)
        for m in tr:
            t += m.time
            if m.type == "note_on" and m.velocity > 0:
                on[m.note].append(t)
            elif m.type in ("note_on", "note_off") and on.get(m.note):
                s = on[m.note].pop(0)
                out.append((m.note, Fraction(s, tpq), Fraction(t - s, tpq)))
    return sorted(out)


def mids(path):
    res = {}
    if os.path.isdir(path):
        for f in sorted(os.listdir(path)):
            p = os.path.join(path, f)
            if f.endswith(".mid"):
                res[f] = open(p, "rb").read()
            elif f.endswith(".zip"):
                res.update(mids(p))
    else:
        with zipfile.ZipFile(path) as z:
            for m in z.namelist():
                if m.endswith(".mid"):
                    res[os.path.basename(m)] = z.read(m)
    return res


old, new = mids(sys.argv[1]), mids(sys.argv[2])
print("old files:", sorted(old))
print("new files:", sorted(new))
for f in sorted(set(old) | set(new)):
    if f not in old or f not in new:
        print(f"== {f}: only in {'new' if f in new else 'old'}")
        continue
    a, b = notes(old[f]), notes(new[f])
    pa = collections.Counter((n, s) for n, s, _ in a)
    pb = collections.Counter((n, s) for n, s, _ in b)
    print(f"== {f}: old {len(a)} notes, new {len(b)} notes")
    for k in sorted((pa - pb).elements(), key=lambda k: k[1]):
        print(f"  only old: pitch {k[0]} onset {float(k[1]):.4f} q")
    for k in sorted((pb - pa).elements(), key=lambda k: k[1]):
        print(f"  only new: pitch {k[0]} onset {float(k[1]):.4f} q")
    da = collections.defaultdict(list)
    for n, s, d in a:
        da[(n, s)].append(d)
    db = collections.defaultdict(list)
    for n, s, d in b:
        db[(n, s)].append(d)
    diff = 0
    for k in sorted(set(da) & set(db), key=lambda k: k[1]):
        if sorted(da[k]) != sorted(db[k]):
            diff += 1
            if diff <= 60:
                print(f"  length: pitch {k[0]} onset {float(k[1]):.4f} q old {[str(x) for x in sorted(da[k])]} new {[str(x) for x in sorted(db[k])]}")
    print(f"  length differences: {diff}")
