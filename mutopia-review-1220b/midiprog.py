# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: midiprog.py PIECEDIR
#
# Prints the program changes of each MIDI file of PIECEDIR, zips included,
# and the number of note-on events of each.
import sys
import os
import io
import zipfile
import mido

d = sys.argv[1]
for f in sorted(os.listdir(d)):
    p = os.path.join(d, f)
    items = []
    if f.endswith(".zip"):
        with zipfile.ZipFile(p) as z:
            items = [(f + "/" + m, z.read(m)) for m in z.namelist() if m.endswith((".mid", ".midi"))]
    elif f.endswith((".mid", ".midi")):
        items = [(f, open(p, "rb").read())]
    for name, data in items:
        mf = mido.MidiFile(file=io.BytesIO(data))
        progs = [(i, m.channel, m.program) for i, t in enumerate(mf.tracks) for m in t if m.type == "program_change"]
        names = [m.name for t in mf.tracks for m in t if m.type == "track_name"]
        n = sum(1 for t in mf.tracks for m in t if m.type == "note_on" and m.velocity > 0)
        print(name, "programs", progs, "tracks", names, "notes", n)
