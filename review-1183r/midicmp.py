# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Compare the MIDI files of a new engraving with the published ones.

Usage: python3 midicmp.py PIECE NEWDIR PUBDIR OUT.json

Each file's notes are (onset, key, length), onset and length in quarter
notes as exact fractions, note-on and note-off paired first in, first out
per track, channel, and key.  Files are paired by a name that maps the new
names to the published ones.
"""

import json
import os
import re
import sys
from collections import Counter
from fractions import Fraction



def read_smf(path):
    """Tracks of a standard MIDI file as lists of (tick, status, data)."""
    data = open(path, "rb").read()
    assert data[:4] == b"MThd", path
    hl = int.from_bytes(data[4:8], "big")
    fmt, ntrk, div = (int.from_bytes(data[8 + 2 * i:10 + 2 * i], "big") for i in range(3))
    pos = 8 + hl
    tracks = []
    while pos < len(data):
        cid = data[pos:pos + 4]
        ln = int.from_bytes(data[pos + 4:pos + 8], "big")
        chunk = data[pos + 8:pos + 8 + ln]
        pos += 8 + ln
        if cid != b"MTrk":
            continue
        ev = []
        i = 0
        t = 0
        status = None

        def vlq():
            nonlocal i
            v = 0
            while True:
                b = chunk[i]
                i += 1
                v = (v << 7) | (b & 0x7F)
                if not b & 0x80:
                    return v

        while i < len(chunk):
            t += vlq()
            b = chunk[i]
            if b == 0xFF:
                typ = chunk[i + 1]
                i += 2
                ln2 = vlq()
                ev.append((t, 0xFF, (typ, chunk[i:i + ln2])))
                i += ln2
                continue
            if b in (0xF0, 0xF7):
                i += 1
                ln2 = vlq()
                i += ln2
                continue
            if b & 0x80:
                status = b
                i += 1
            n = 1 if (status & 0xF0) in (0xC0, 0xD0) else 2
            ev.append((t, status, tuple(chunk[i:i + n])))
            i += n
        tracks.append(ev)
    return div, tracks


def notes(path):
    div, tracks = read_smf(path)
    out = []
    keysigs = []
    for ti, track in enumerate(tracks):
        pending = {}
        for t, status, d in track:
            if status == 0xFF:
                typ, payload = d
                if typ == 0x59 and len(payload) >= 2:
                    sf = payload[0] - 256 if payload[0] > 127 else payload[0]
                    keysigs.append((ti, Fraction(t, div), f"{sf} {payload[1]}"))
                continue
            kind = status & 0xF0
            ch = status & 0x0F
            if kind == 0x90 and d[1] > 0:
                pending.setdefault((ch, d[0]), []).append(t)
            elif kind == 0x80 or (kind == 0x90 and d[1] == 0):
                q = pending.get((ch, d[0]))
                if q:
                    s = q.pop(0)
                    out.append((Fraction(s, div), d[0], Fraction(t - s, div)))
        for (ch, key), q in pending.items():
            for s in q:
                out.append((Fraction(s, div), key, None))
    return out, keysigs


def key_of(piece, rel):
    name = rel[:-4] if rel.endswith(".mid") else rel
    base = os.path.basename(name)
    if piece.endswith("k130"):
        base = re.sub(r"^k130-score", "k130", base)
        return base
    if piece.endswith("hallelujah"):
        return {"combined-score": "hallelujah"}.get(base, base)
    if piece.endswith("vivaldi-o3"):
        m = re.match(r"^(\d)/(.*)$", name)
        if m:
            n, rest = m.groups()
            rest = re.sub(r"^score", "", rest)
            return f"concerto-{n}" + ("-" + rest.lstrip("-") if rest else "")
        return base
    return base


def main():
    piece, newdir, pubdir, outpath = sys.argv[1:5]

    def collect(d):
        r = {}
        for root, _, files in os.walk(d):
            for f in files:
                if f.endswith(".mid") or f.endswith(".midi"):
                    p = os.path.join(root, f)
                    rel = os.path.relpath(p, d).replace(".midi", ".mid")
                    r[key_of(piece, rel)] = p
        return r

    new = collect(newdir)
    pub = collect(pubdir)
    result = {"piece": piece, "pairs": [], "only_new": sorted(set(new) - set(pub)),
              "only_published": sorted(set(pub) - set(new))}
    for k in sorted(set(new) & set(pub)):
        a, ka = notes(pub[k])
        b, kb = notes(new[k])
        ok_ = Counter((o, n) for o, n, _ in a)
        nk_ = Counter((o, n) for o, n, _ in b)
        same_onsets = ok_ == nk_
        od = Counter(a)
        nd = Counter(b)
        dur_diff = sum((od - nd).values())
        ratios = Counter()
        if same_onsets and od != nd:
            # Pair lengths by onset and key
            pa = {}
            for o, n, l in sorted(a, key=lambda x: (x[0], x[1], x[2] or 0)):
                pa.setdefault((o, n), []).append(l)
            pb = {}
            for o, n, l in sorted(b, key=lambda x: (x[0], x[1], x[2] or 0)):
                pb.setdefault((o, n), []).append(l)
            for key in pa:
                for la, lb in zip(sorted(pa[key], key=lambda x: x or 0), sorted(pb[key], key=lambda x: x or 0)):
                    if la != lb and la and lb:
                        ratios[str(lb / la)] += 1
        result["pairs"].append({
            "name": k, "published": os.path.relpath(pub[k], pubdir), "new": os.path.relpath(new[k], newdir),
            "notes_published": len(a), "notes_new": len(b),
            "same_pitch_onset": same_onsets,
            "only_published": [(str(o), n) for (o, n) in (ok_ - nk_).elements()][:20],
            "only_new": [(str(o), n) for (o, n) in (nk_ - ok_).elements()][:20],
            "n_only_published": sum((ok_ - nk_).values()), "n_only_new": sum((nk_ - ok_).values()),
            "length_differs": dur_diff,
            "length_ratios_new_over_published": dict(ratios.most_common(10)),
            "keysigs_new": [(t, str(o), k2) for t, o, k2 in kb][:10],
            "keysigs_published": [(t, str(o), k2) for t, o, k2 in ka][:10],
        })
    with open(outpath, "w") as f:
        json.dump(result, f, indent=1)
    n = len(result["pairs"])
    same = sum(p["same_pitch_onset"] for p in result["pairs"])
    ld = [p for p in result["pairs"] if p["length_differs"]]
    print(f"{piece}: {n} pairs, {same} with the same pitches and onsets; "
          f"{len(ld)} with lengths that differ, {sum(p['length_differs'] for p in ld)} notes; "
          f"only new {result['only_new']}; only published {result['only_published']}")


main()
