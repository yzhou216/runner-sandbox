# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: progs.py MIDI...
#
# Prints the program changes and the instrument names of each MIDI file.
import sys
import mido

for p in sys.argv[1:]:
    mf = mido.MidiFile(p)
    ev = [(i, m.type, getattr(m, "program", getattr(m, "name", None)))
          for i, t in enumerate(mf.tracks) for m in t
          if m.type in ("program_change", "instrument_name", "track_name")]
    print(p, ev)
