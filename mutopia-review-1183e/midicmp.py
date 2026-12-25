# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: midicmp.py PIECEDIR PUBZIP PIECE OUT.tsv
#
# Compares the notes of each MIDI file of the new build (PIECEDIR, the
# dist/ftp directory of the piece) with the published file of the same
# music in PUBZIP: pitch, start, and end in quarter notes, ignoring track,
# channel, and velocity.  Writes one line per new file: the published
# name, the note counts, the result, and the first differences.  Also
# lists the key signatures of each new file.
import io
import os
import re
import sys
import zipfile
import collections
import mido


def notes(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    tpq = mf.ticks_per_beat
    rows, keys = [], []
    for tr in mf.tracks:
        t = 0
        on = collections.defaultdict(list)
        for msg in tr:
            t += msg.time
            if msg.type == "key_signature":
                keys.append(msg.key)
            if msg.type == "note_on" and msg.velocity > 0:
                on[msg.note].append(t)
            elif msg.type in ("note_off", "note_on"):
                q = on.get(msg.note)
                if q:
                    s = q.pop(0)
                    rows.append((msg.note, round(s / tpq, 4), round(t / tpq, 4)))
    return sorted(rows), keys


def mids(path):
    out = {}
    if path.endswith(".zip"):
        with zipfile.ZipFile(path) as z:
            for m in z.namelist():
                if m.endswith(".mid"):
                    out[m] = z.read(m)
    elif path.endswith(".mid"):
        out[os.path.basename(path)] = open(path, "rb").read()
    return out


def pubname(new, piece):
    name = piece.rsplit("/", 1)[-1]
    if name == "k130":
        return re.sub(r"^k130(-\d+)?\.mid$", r"k130-score\1.mid", new)
    if name == "hallelujah":
        return "combined-score.mid" if new == "hallelujah.mid" else new
    if name == "vivaldi-o3":
        m = re.match(r"concerto-(\d)(?:-([A-Za-z]+))?(-\d+)?\.mid$", new)
        if m:
            return f"{m.group(1)}/{m.group(2) or 'score'}{m.group(3) or ''}.mid"
    return new


def main():
    piecedir, pubzip, piece, out = sys.argv[1:5]
    new = {}
    for f in sorted(os.listdir(piecedir)):
        new.update(mids(os.path.join(piecedir, f)))
    pub = {}
    if os.path.exists(pubzip):
        pub = mids(pubzip)
    pubbase = {os.path.basename(k): k for k in pub}
    with open(out, "w") as fo:
        print("new\tpub\tn_new\tn_pub\tresult\tkeys\tdiff", file=fo)
        used = set()
        for k in sorted(new):
            nn, keys = notes(new[k])
            p = pubname(os.path.basename(k), piece)
            pk = p if p in pub else pubbase.get(p) if "/" not in p else None
            if pk is None:
                pk = next((q for q in pub if q.endswith("/" + p) or q == p), None)
            if pk is None:
                print(k, p, len(nn), "", "nopub", ",".join(keys), "", sep="\t", file=fo)
                continue
            used.add(pk)
            pn, _ = notes(pub[pk])
            if nn == pn:
                res, diff = "same", ""
            else:
                cn, cp = collections.Counter(nn), collections.Counter(pn)
                extra = sorted((cn - cp).elements())[:6]
                miss = sorted((cp - cn).elements())[:6]
                res = "differ"
                diff = f"new-only {len(list((cn - cp).elements()))} {extra}; pub-only {len(list((cp - cn).elements()))} {miss}"
            print(k, pk, len(nn), len(pn), res, ",".join(keys), diff, sep="\t", file=fo)
        for q in sorted(set(pub) - used):
            pn, _ = notes(pub[q])
            print("", q, "", len(pn), "unmatched-pub", "", "", sep="\t", file=fo)


if __name__ == "__main__":
    main()
