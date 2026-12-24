# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: pubmidi.py PUBDIR REPORTDIR
#
# Compares the MIDI notes of an engraved state (midi.tsv of measure.py in
# REPORTDIR) with the MIDI files of the published archive unpacked in
# PUBDIR.  For each engraved file, prints the published files whose notes
# (track, channel, pitch, onset, offset) are the same, ignoring velocity,
# and the same when tracks are ignored, or "NONE".  Also prints the key
# signature and other meta events of each engraved file.
import sys
import os
import io
import csv
import collections
import mido


def notes_of(mf):
    rows = []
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
                    rows.append((ti, msg.channel, msg.note, q.pop(0), t))
    return rows


def norm(rows, tpq):
    # Scale times to 384 ticks a quarter
    return sorted((r[0], r[1], r[2], r[3] * 384 // tpq, r[4] * 384 // tpq) for r in rows)


def main():
    pub, rep = sys.argv[1], sys.argv[2]
    P = {}
    for root, _, fs in os.walk(pub):
        for f in fs:
            if f.endswith(".mid") or f.endswith(".midi"):
                p = os.path.join(root, f)
                mf = mido.MidiFile(p)
                P[os.path.relpath(p, pub)] = norm(notes_of(mf), mf.ticks_per_beat)
    S = collections.defaultdict(list)
    tpq = {}
    for r in csv.DictReader(open(os.path.join(rep, "midi.tsv")), delimiter="\t"):
        if r["tpq"] == "ERROR":
            continue
        tpq[r["key"]] = int(r["tpq"])
        S[r["key"]].append((int(r["track"]), int(r["channel"]), int(r["note"]), int(r["on"]), int(r["off"])))
    match = 0
    for k in sorted(S):
        a = norm(S[k], tpq[k])
        same = [p for p, b in P.items() if b == a]
        a2 = sorted(x[2:] for x in a)
        same2 = [p for p, b in P.items() if sorted(x[2:] for x in b) == a2]
        match += bool(same2)
        print(f"{k}\t{len(a)} notes\texact {','.join(same) or 'NONE'}\tnotrack {','.join(same2) or 'NONE'}")
    print(f"total {len(S)} engraved, {match} with the notes of a published file; published {len(P)}")


if __name__ == "__main__":
    main()
