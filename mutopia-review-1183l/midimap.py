# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: midimap.py NAME PUBZIP NEWDIR
#
# Compares the MIDI files of the published archive PUBZIP with those of
# the new build in NEWDIR (loose .mid files and members of *-mids.zip),
# mapping the published names to the new ones: k130-score -> k130,
# combined-score -> hallelujah, N/score -> concerto-N, N/INST ->
# concerto-N-INST.  Per file: notes, notes as (pitch, onset) only in one,
# notes of the same pitch and onset whose duration differs, with the most
# common duration ratios.  Unmatched files are listed.
import io
import os
import re
import sys
import zipfile
import collections
from fractions import Fraction
import mido
import mido.midifiles.meta as _meta


class _Keys(dict):
    def __missing__(self, key):
        return "C"


_meta._key_signature_decode = _Keys(_meta._key_signature_decode)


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


def newfiles(d):
    out = {}
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        if f.endswith(".mid"):
            out[f] = open(p, "rb").read()
        elif f.endswith("-mids.zip"):
            with zipfile.ZipFile(p) as z:
                for m in z.namelist():
                    if m.endswith(".mid"):
                        out[m.rsplit("/", 1)[-1]] = z.read(m)
    return out


def mapname(m):
    m = m.replace("k130-score", "k130").replace("combined-score", "hallelujah")
    r = re.fullmatch(r"(\d)/(.*)\.mid", m)
    if r:
        n, rest = r.groups()
        rest = re.sub(r"^score", "", rest)
        return f"concerto-{n}{'-' if rest and not rest.startswith('-') else ''}{rest}.mid"
    return m


def main():
    name, pub, newdir = sys.argv[1:4]
    with zipfile.ZipFile(pub) as z:
        o = {mapname(m): z.read(m) for m in z.namelist() if m.endswith(".mid")}
    n = newfiles(newdir)
    print(f"{name}\tpublished {len(o)}\tnew {len(n)}\tonly_published {sorted(set(o) - set(n))}\tonly_new {sorted(set(n) - set(o))}")
    for m in sorted(set(o) & set(n)):
        a, b = notes(o[m]), notes(n[m])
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
        top = ", ".join(f"{c}x {r}" for r, c in ratios.most_common(4))
        oo = sorted((pa - pb).elements())[:6]
        on = sorted((pb - pa).elements())[:6]
        print(f"{name}\t{m}\told {len(a)}\tnew {len(b)}\tonly_old {sum((pa - pb).values())}\tonly_new {sum((pb - pa).values())}\tdur_differ {common - same}\t{top}\t{[(p, float(s)) for p, s in oo]}\t{[(p, float(s)) for p, s in on]}")


if __name__ == "__main__":
    main()
