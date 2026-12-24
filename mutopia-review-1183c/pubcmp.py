# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: pubcmp.py ZIP REPORTDIR: engraved MIDI notes (pitch, onset, offset) against a published zip
import sys, io, csv, zipfile, collections, mido
def notes(mf):
    rows = []
    tpq = mf.ticks_per_beat
    for tr in mf.tracks:
        t = 0; on = collections.defaultdict(list)
        for m in tr:
            t += m.time
            if m.type == "note_on" and m.velocity > 0: on[(m.channel, m.note)].append(t)
            elif m.type in ("note_on", "note_off"):
                q = on.get((m.channel, m.note))
                if q: rows.append((m.note, q.pop(0) * 384 // tpq, t * 384 // tpq))
    return rows
z = zipfile.ZipFile(sys.argv[1])
P = {n: notes(mido.MidiFile(file=io.BytesIO(z.read(n)))) for n in z.namelist() if n.endswith((".mid", ".midi"))}
S = collections.defaultdict(list); tpq = {}
for r in csv.DictReader(open(sys.argv[2] + "/midi.tsv"), delimiter="\t"):
    if r["tpq"] == "ERROR": continue
    t = int(r["tpq"]); S[r["key"]].append((int(r["note"]), int(r["on"]) * 384 // t, int(r["off"]) * 384 // t))
full = po = 0
for k in sorted(S):
    a = collections.Counter(S[k]); a2 = collections.Counter(x[:2] for x in S[k])
    m = [p for p, b in P.items() if collections.Counter(b) == a]
    m2 = [p for p, b in P.items() if collections.Counter(x[:2] for x in b) == a2]
    full += bool(m); po += bool(m2)
    if not m:
        best = min(P, key=lambda p: sum(((collections.Counter(x[:2] for x in P[p]) - a2) + (a2 - collections.Counter(x[:2] for x in P[p]))).values()))
        bb = collections.Counter(x[:2] for x in P[best])
        print(k, len(S[k]), "pitch+onset match:", ",".join(m2) or "NONE", "| best", best, len(P[best]), "diff", sum(((bb - a2) + (a2 - bb)).values()))
print(f"engraved {len(S)}, full match {full}, pitch+onset match {po}, published {len(P)}: {sorted(P)[:3]}")
