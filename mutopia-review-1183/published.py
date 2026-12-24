# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: published.py PIECE HEADDIR PUBDIR OUT
#
# Compares the files that the build wrote for PIECE at the head (HEADDIR,
# the dist/ftp directory of the piece) with the files that
# www.mutopiaproject.org publishes for it (PUBDIR, as downloaded): for each
# MIDI file, the notes as pitch and onset in quarter notes over all tracks;
# for each PDF, the number of pages.  Head names are mapped to the
# published names: the full scores of hallelujah and k130 were
# combined-score and k130-score, and the scores and parts of concerto N
# of vivaldi-o3 were N/score and N/INSTRUMENT.  Writes OUT/PIECE.midi.tsv,
# OUT/PIECE.pages.tsv, and OUT/PIECE.names.txt.
import sys
import os
import io
import re
import zipfile
import collections
from fractions import Fraction
import mido
import pymupdf


def files(d):
    """Name and bytes of each MIDI file and PDF of d, from zips as well."""
    out = {}
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        if not os.path.isfile(p):
            continue
        data = open(p, "rb").read()
        if f.endswith(".zip"):
            try:
                with zipfile.ZipFile(io.BytesIO(data)) as z:
                    for m in z.namelist():
                        if m.endswith((".mid", ".midi", ".pdf")):
                            out[(f, m)] = z.read(m)
            except zipfile.BadZipFile:
                print("bad zip", p, file=sys.stderr)
        elif f.endswith((".mid", ".midi", ".pdf")):
            out[("", f)] = data
    return out


def norm_pub(piece, zipname, m):
    """Published member name without a leading directory of the piece,
    without -a4 or -let, and with .mid for .midi."""
    m = re.sub(r"\.midi$", ".mid", m)
    m = re.sub(r"^" + re.escape(piece) + r"(-lys)?/", "", m)
    m = re.sub(r"-(a4|let)(?=(-\d+)?\.pdf$)", "", m)
    size = "let" if "-let" in zipname else "a4" if "-a4" in zipname else ""
    return size, m


def norm_head(piece, zipname, m):
    m2 = re.sub(r"-(a4|let)\.pdf$", ".pdf", m)
    size = "let" if m.endswith("-let.pdf") else "a4" if m.endswith("-a4.pdf") else ""
    stem, ext = os.path.splitext(m2)
    if piece == "k130":
        mm = re.fullmatch(r"k130(-\d+)?", stem)
        if mm:
            stem = "k130-score" + (mm.group(1) or "")
    elif piece == "hallelujah":
        mm = re.fullmatch(r"hallelujah(-\d+)?", stem)
        if mm:
            stem = "combined-score" + (mm.group(1) or "")
    elif piece == "vivaldi-o3":
        mm = re.fullmatch(r"concerto-(\d)(-\d+)?", stem)
        if mm:
            stem = f"{mm.group(1)}/score" + (mm.group(2) or "")
        else:
            mm = re.fullmatch(r"concerto-(\d)-([A-Za-z]+)(-\d+)?", stem)
            if mm:
                stem = f"{mm.group(1)}/{mm.group(2)}" + (mm.group(3) or "")
    return size, stem + ext


def notes(data):
    mf = mido.MidiFile(file=io.BytesIO(data))
    tpq = mf.ticks_per_beat
    c = collections.Counter()
    for tr in mf.tracks:
        t = 0
        for msg in tr:
            t += msg.time
            if msg.type == "note_on" and msg.velocity > 0:
                c[(msg.note, Fraction(t, tpq))] += 1
    return c


def main():
    piece, headdir, pubdir, out = sys.argv[1:5]
    os.makedirs(out, exist_ok=True)
    head = files(headdir)
    pub = files(pubdir)
    H = {}
    for (z, m), data in head.items():
        H[norm_head(piece, z, m)] = (z, m, data)
    P = {}
    for (z, m), data in pub.items():
        P[norm_pub(piece, z, m)] = (z, m, data)
    with open(os.path.join(out, f"{piece}.names.txt"), "w") as f:
        print("head:", *sorted(f"{z}/{m}" for z, m in head), sep="\n  ", file=f)
        print("published:", *sorted(f"{z}/{m}" for z, m in pub), sep="\n  ", file=f)
        print("head only:", *sorted(f"{k}" for k in set(H) - set(P)), sep="\n  ", file=f)
        print("published only:", *sorted(f"{k}" for k in set(P) - set(H)), sep="\n  ", file=f)
    with open(os.path.join(out, f"{piece}.midi.tsv"), "w") as f:
        print("name\thead\tpublished\thead_notes\tpub_notes\tdiff", file=f)
        for k in sorted(set(H) | set(P)):
            if not k[1].endswith(".mid"):
                continue
            h, p = H.get(k), P.get(k)
            nh = notes(h[2]) if h else collections.Counter()
            npb = notes(p[2]) if p else collections.Counter()
            d = sum(((nh - npb) + (npb - nh)).values())
            print(k[1], f"{h[0]}/{h[1]}" if h else "-", f"{p[0]}/{p[1]}" if p else "-",
                  sum(nh.values()), sum(npb.values()), d, sep="\t", file=f)
    with open(os.path.join(out, f"{piece}.pages.tsv"), "w") as f:
        print("size\tname\thead_pages\tpub_pages\tdelta", file=f)
        for k in sorted(set(H) | set(P)):
            if not k[1].endswith(".pdf"):
                continue
            h, p = H.get(k), P.get(k)
            nh = len(pymupdf.open(stream=h[2], filetype="pdf")) if h else -1
            npb = len(pymupdf.open(stream=p[2], filetype="pdf")) if p else -1
            print(k[0], k[1], nh, npb, nh - npb if h and p else "-", sep="\t", file=f)


if __name__ == "__main__":
    main()
