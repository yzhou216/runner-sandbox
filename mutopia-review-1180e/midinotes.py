# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Print the notes of MIDI files: file, track, channel, pitch, onset, end.

Usage: midinotes.py OUT.tsv MIDI...  Ticks are converted to quarter notes.
"""

import os
import sys
from fractions import Fraction

import mido

rows = []
for path in sys.argv[2:]:
    mf = mido.MidiFile(path)
    tpq = mf.ticks_per_beat
    for ti, tr in enumerate(mf.tracks):
        t = 0
        on = {}
        for msg in tr:
            t += msg.time
            if msg.type == "note_on" and msg.velocity > 0:
                on.setdefault((msg.channel, msg.note), []).append(t)
            elif msg.type in ("note_off", "note_on"):
                st = on.get((msg.channel, msg.note))
                if st:
                    s = st.pop(0)
                    rows.append((os.path.basename(path), ti, msg.channel, msg.note, Fraction(s, tpq), Fraction(t, tpq)))
rows.sort(key=lambda r: (r[0], r[1], r[4], r[3]))
with open(sys.argv[1], "w") as f:
    for r in rows:
        f.write("\t".join(str(v) for v in r) + "\n")
