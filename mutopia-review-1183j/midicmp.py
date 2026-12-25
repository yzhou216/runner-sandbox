# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: midicmp.py PIECE NEWDIR PUBDIR
#
# Compares each MIDI file of the new build in NEWDIR (.mid files and the
# members of -mids.zip files) with the published MIDI file in PUBDIR whose
# notes, as (pitch, onset), overlap it most, whatever the file names,
# tracks, and channels.  Prints one line per new file: the published file
# it matches, the note counts, the notes only in one of them by pitch and
# onset, the notes of equal pitch and onset whose duration differs, and
# the most common ratios new/old of those durations.
import io
import os
import sys
import zipfile
import collections
from fractions import Fraction
import mido
import mido.midifiles.meta as _meta


class _Keys(dict):
    def __missing__(self, key):
        return "C"


# Key signatures beyond 7 sharps or flats, as \transposition writes them
_meta._key_signature_decode = _Keys(_meta._key_signature_decode)


def notes(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    tpq = mf.ticks_per_beat
    out = []
    keys = []
    for tr in mf.tracks:
        t = 0
        on = collections.defaultdict(list)
        for msg in tr:
            t += msg.time
            if msg.type == "key_signature":
                keys.append(msg.key)
            if msg.type == "note_on" and msg.velocity > 0:
                on[(msg.channel, msg.note)].append(t)
            elif msg.type in ("note_off", "note_on"):
                q = on.get((msg.channel, msg.note))
                if q:
                    s = q.pop(0)
                    out.append((msg.note, Fraction(s, tpq), Fraction(t - s, tpq)))
    return out


def raw_keys(data):
    """Key signature meta events as (sharps, minor) straight from the bytes."""
    out = []
    i = 0
    while True:
        i = data.find(b"\xff\x59\x02", i)
        if i < 0:
            return out
        sf = data[i + 3]
        out.append((sf - 256 if sf > 127 else sf, data[i + 4]))
        i += 5


def files(d):
    out = {}
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        if f.endswith(".mid"):
            out[f] = open(p, "rb").read()
        elif f.endswith(".zip"):
            with zipfile.ZipFile(p) as z:
                for m in z.namelist():
                    if m.endswith(".mid"):
                        out[f"{f}/{m}"] = z.read(m)
    return out


def main():
    piece, newdir, pubdir = sys.argv[1:4]
    new, pub = files(newdir), files(pubdir)
    pubn = {k: notes(v) for k, v in pub.items()}
    pubc = {k: collections.Counter((p, s) for p, s, _ in v) for k, v in pubn.items()}
    used = collections.Counter()
    for k in sorted(new):
        a = notes(new[k])
        ca = collections.Counter((p, s) for p, s, _ in a)
        best = None
        for pk, cb in pubc.items():
            common = sum((ca & cb).values())
            score = common / max(1, max(sum(ca.values()), sum(cb.values())))
            if best is None or score > best[0]:
                best = (score, pk)
        if best is None:
            print(f"{piece}\t{k}\tno published file")
            continue
        pk = best[1]
        used[pk] += 1
        b = pubn[pk]
        cb = pubc[pk]
        db = collections.defaultdict(list)
        for p, s, d in b:
            db[(p, s)].append(d)
        da = collections.defaultdict(list)
        for p, s, d in a:
            da[(p, s)].append(d)
        differ = 0
        ratios = collections.Counter()
        for key, ds in da.items():
            if key in db:
                for x, y in zip(sorted(ds), sorted(db[key])):
                    if x != y:
                        differ += 1
                        ratios[x / y if y else None] += 1
        top = ", ".join(f"{c}x {r}" for r, c in ratios.most_common(5))
        print(f"{piece}\t{k}\t{pk}\tnew {len(a)}\tpub {len(b)}\tonly_new {sum((ca - cb).values())}"
              f"\tonly_pub {sum((cb - ca).values())}\tdur_differ {differ}\tkeys {sorted(set(raw_keys(new[k])))}\t{top}")
    for pk in sorted(pub):
        if not used[pk]:
            print(f"{piece}\tunmatched published {pk}\tnotes {len(pubn[pk])}")


if __name__ == "__main__":
    main()
