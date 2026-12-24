# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: midiold.py OLD.zip NEW.zip
#
# Compares the note events of the MIDI files of two zip files, member by
# member of the same name: the notes as (pitch, onset), the onset in
# quarter notes, and then their lengths, whatever the tracks and
# channels, and prints the differences.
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


def main():
    old, new = (zipfile.ZipFile(p) for p in sys.argv[1:3])
    on, nn = set(old.namelist()), set(new.namelist())
    print("only old:", sorted(on - nn), "only new:", sorted(nn - on))
    for m in sorted(on & nn):
        a, b = notes(old.read(m)), notes(new.read(m))
        pa = collections.Counter((p, s) for p, s, _ in a)
        pb = collections.Counter((p, s) for p, s, _ in b)
        print(f"== {m}: notes {len(a)} old, {len(b)} new; pitch/onset only old {sum((pa - pb).values())}, only new {sum((pb - pa).values())}")
        for (p, s), c in sorted((pa - pb).items())[:20]:
            print(f"  only old: pitch {p} onset {s} x{c}")
        for (p, s), c in sorted((pb - pa).items())[:20]:
            print(f"  only new: pitch {p} onset {s} x{c}")
        la = collections.Counter((p, s, d) for p, s, d in a)
        lb = collections.Counter((p, s, d) for p, s, d in b)
        diff = sorted(((la - lb) + (lb - la)).items())
        print(f"  length differences: {len(diff)}")
        for (p, s, d), c in diff[:40]:
            print(f"    {'old' if (p, s, d) in la and la[(p, s, d)] > lb[(p, s, d)] else 'new'} pitch {p} onset {s} length {d} x{c}")


if __name__ == "__main__":
    main()
