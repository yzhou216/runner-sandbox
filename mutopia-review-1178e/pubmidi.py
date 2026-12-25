# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: pubmidi.py NEW.mid PUB.mid
#
# Compares the notes of two MIDI files by onset and pitch, in quarter
# notes, over all tracks: notes only in one file, split by whether the
# other holds that onset and pitch at all, and, of the notes at the same
# onset and pitch, how many differ in duration, are shorter, and are half
# as long.
import collections
import sys
import mido


def notes(path):
    mf = mido.MidiFile(path)
    tpq = mf.ticks_per_beat
    out = []
    for tr in mf.tracks:
        t = 0
        on = collections.defaultdict(list)
        for m in tr:
            t += m.time
            if m.type == "note_on" and m.velocity > 0:
                on[(m.channel, m.note)].append(t)
            elif m.type in ("note_on", "note_off"):
                q = on.get((m.channel, m.note))
                if q:
                    s = q.pop(0)
                    out.append((round(s / tpq, 4), m.note, round((t - s) / tpq, 4)))
    return out


new, pub = notes(sys.argv[1]), notes(sys.argv[2])
cn = collections.Counter((o, p) for o, p, _ in new)
cp = collections.Counter((o, p) for o, p, _ in pub)
only_new = cn - cp
only_pub = cp - cn
print("notes", len(new), len(pub))
print("only_new", sum(only_new.values()), "held_by_pub", sum(v for k, v in only_new.items() if k in cp),
      "not_held", sum(v for k, v in only_new.items() if k not in cp))
print("only_pub", sum(only_pub.values()), "held_by_new", sum(v for k, v in only_pub.items() if k in cn),
      "not_held", sum(v for k, v in only_pub.items() if k not in cn))
dn = collections.defaultdict(list)
dp = collections.defaultdict(list)
for o, p, d in new:
    dn[(o, p)].append(d)
for o, p, d in pub:
    dp[(o, p)].append(d)
diff = shorter = half = 0
for k in dn:
    if k in dp:
        for a, b in zip(sorted(dn[k]), sorted(dp[k])):
            if abs(a - b) > 1e-3:
                diff += 1
                if a < b:
                    shorter += 1
                    if abs(2 * a - b) < 1e-2:
                        half += 1
print("duration_differs", diff, "shorter", shorter, "half", half)
