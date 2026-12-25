# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: midi.py PIECEDIR OUTDIR [PUBLISHED.zip]
#
# Writes OUTDIR/notes.tsv (every note of every MIDI file of the piece:
# file, pitch, onset and duration in quarter notes), OUTDIR/lyrics.tsv
# (every lyric event: file, track, onset, text), OUTDIR/keys.tsv (key
# signature events), and, given the published zip, OUTDIR/compare.tsv:
# per file pair, the notes only in one of them as (pitch, onset), and
# the notes of both whose durations differ, with the most common ratios.
import io
import os
import re
import sys
import zipfile
import collections
from fractions import Fraction
import mido
import mido.midifiles.meta as _meta


ODD_KEYS = []


class _Keys(dict):
    def __missing__(self, key):
        ODD_KEYS.append(key)
        return "C"


_meta._key_signature_decode = _Keys(_meta._key_signature_decode)


def members(path):
    with zipfile.ZipFile(path) as z:
        return {m: z.read(m) for m in z.namelist() if m.endswith(".mid")}


def read(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    tpq = mf.ticks_per_beat
    notes, lyr, keys = [], [], []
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
                    s = q.pop(0)
                    notes.append((msg.note, Fraction(s, tpq), Fraction(t - s, tpq)))
            elif msg.type == "lyrics":
                lyr.append((ti, Fraction(t, tpq), msg.text))
            elif msg.type == "key_signature":
                keys.append((ti, Fraction(t, tpq), msg.key))
    while ODD_KEYS:
        keys.append(("raw", 0, ODD_KEYS.pop()))
    return notes, lyr, keys


def pubname(n):
    """Published member name for a new member name."""
    n = n.replace("hallelujah.mid", "combined-score.mid")
    n = re.sub(r"^k130(-\d+)?\.mid$", lambda m: f"k130-score{m[1] or ''}.mid", n)
    m0 = re.match(r"concerto-(\d)\.mid$", n)
    if m0:
        return f"{m0[1]}/score.mid"
    m = re.match(r"concerto-(\d)-(.+)$", n)
    if m:
        rest = m[2]
        if re.match(r"\d+\.mid$", rest):
            return f"{m[1]}/score-{rest}"
        return f"{m[1]}/{rest}"
    return n


def main():
    piecedir, out = sys.argv[1:3]
    pub = sys.argv[3] if len(sys.argv) > 3 else None
    os.makedirs(out, exist_ok=True)
    new = {}
    for f in sorted(os.listdir(piecedir)):
        if f.endswith("-mids.zip"):
            new.update(members(os.path.join(piecedir, f)))
        elif f.endswith(".mid"):
            new[f] = open(os.path.join(piecedir, f), "rb").read()
    nt, ly, ks = open(f"{out}/notes.tsv", "w"), open(f"{out}/lyrics.tsv", "w"), open(f"{out}/keys.tsv", "w")
    parsed = {}
    for m in sorted(new):
        notes, lyr, keys = read(new[m])
        parsed[m] = notes
        for p, s, d in sorted(notes):
            print(m, p, s, d, sep="\t", file=nt)
        for ti, s, txt in lyr:
            print(m, ti, s, repr(txt), sep="\t", file=ly)
        for ti, s, k in keys:
            print(m, ti, s, k, sep="\t", file=ks)
    nt.close(), ly.close(), ks.close()
    if not pub:
        return
    old = {}
    with zipfile.ZipFile(pub) as z:
        for n in z.namelist():
            if n.endswith(".mid"):
                old[re.sub(r"^[^/]*-mids/", "", n)] = z.read(n)
    with open(f"{out}/compare.tsv", "w") as co:
        print("new\tpublished\tn_new\tn_old\tonly_new\tonly_old\tdur_differ\tratios", file=co)
        used = set()
        for m in sorted(parsed):
            pn = pubname(m)
            cand = [k for k in old if k == pn or k.endswith("/" + pn)]
            if not cand:
                print(m, "MISSING", len(parsed[m]), "", "", "", "", "", sep="\t", file=co)
                continue
            used.add(cand[0])
            a, _, _ = read(old[cand[0]])
            b = parsed[m]
            pa = collections.Counter((p, s) for p, s, _ in a)
            pb = collections.Counter((p, s) for p, s, _ in b)
            la, lb = collections.Counter(a), collections.Counter(b)
            common = sum((pa & pb).values())
            same = sum((la & lb).values())
            da = {}
            for p, s, d in a:
                da.setdefault((p, s), d)
            ratios = collections.Counter()
            for p, s, d in b:
                if (p, s) in da and da[(p, s)] != d and da[(p, s)]:
                    ratios[d / da[(p, s)]] += 1
            top = ", ".join(f"{c}x{r}" for r, c in ratios.most_common(4))
            print(m, cand[0], len(b), len(a), sum((pb - pa).values()), sum((pa - pb).values()), common - same, top,
                  sep="\t", file=co)
        for k in sorted(set(old) - used):
            print("UNMATCHED", k, "", "", "", "", "", "", sep="\t", file=co)


if __name__ == "__main__":
    main()
