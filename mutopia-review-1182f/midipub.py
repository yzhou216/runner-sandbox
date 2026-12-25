# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: midipub.py NAME OLD NEW
#
# Compares the notes of the published MIDI files OLD with the new ones NEW,
# each a .mid file or a zip file of them, member by member of the same
# name, whatever the tracks and channels: the notes as (pitch, onset) only
# in one of them, and the notes at a pitch and onset of both whose
# duration differs.  Prints one summary line per member.
import io
import sys
import zipfile
import collections
from fractions import Fraction
import mido


def notes(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    tpq = mf.ticks_per_beat
    out = []
    for tr in mf.tracks:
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
                    out.append((msg.note, Fraction(s, tpq), Fraction(t - s, tpq)))
    return out


def files(path):
    if path.endswith(".zip"):
        z = zipfile.ZipFile(path)
        return {m: z.read(m) for m in z.namelist() if m.endswith(".mid")}
    return {path.rsplit("/", 1)[-1]: open(path, "rb").read()}


def main():
    name, old, new = sys.argv[1:4]
    o, n = files(old), files(new)
    if set(o) != set(n):
        print(f"{name}\tmembers only old {sorted(set(o) - set(n))} only new {sorted(set(n) - set(o))}")
    for m in sorted(set(o) & set(n)):
        a, b = notes(o[m]), notes(n[m])
        pa = collections.Counter((p, s) for p, s, _ in a)
        pb = collections.Counter((p, s) for p, s, _ in b)
        la = collections.Counter(a)
        lb = collections.Counter(b)
        common = sum((pa & pb).values())
        same = sum((la & lb).values())
        print(f"{name}\t{m}\told {len(a)}\tnew {len(b)}\tonly_old {sum((pa - pb).values())}\tonly_new {sum((pb - pa).values())}\tdur_differ {common - same}")


if __name__ == "__main__":
    main()
