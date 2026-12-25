# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Compare the MIDI files and PDF page counts of a new build of a piece
with the published files.

Usage: compare.py TAG NEWDIR PUBDIR OUT

NEWDIR and PUBDIR each hold mid/, pdf/a4/, and pdf/let/.  Writes OUT/midi.txt
and OUT/pages.txt.
"""

import collections
import fractions
import os
import re
import struct
import sys

import pymupdf


def read_midi(path):
    data = open(path, "rb").read()
    if data[:4] != b"MThd":
        raise ValueError("not MIDI")
    hl = struct.unpack(">I", data[4:8])[0]
    fmt, ntrk, div = struct.unpack(">HHH", data[8:14])
    pos = 8 + hl
    notes = []
    keys = []
    for tr in range(ntrk):
        if data[pos:pos + 4] != b"MTrk":
            break
        ln = struct.unpack(">I", data[pos + 4:pos + 8])[0]
        p = pos + 8
        end = p + ln
        pos = end
        t = 0
        status = None
        on = collections.defaultdict(list)
        while p < end:
            v = 0
            while True:
                b = data[p]
                p += 1
                v = (v << 7) | (b & 0x7F)
                if not b & 0x80:
                    break
            t += v
            b = data[p]
            if b == 0xFF:
                typ = data[p + 1]
                p += 2
                ln2 = 0
                while True:
                    c = data[p]
                    p += 1
                    ln2 = (ln2 << 7) | (c & 0x7F)
                    if not c & 0x80:
                        break
                if typ == 0x59:
                    sf = struct.unpack("b", data[p:p + 1])[0]
                    keys.append((tr, t, sf, data[p + 1]))
                p += ln2
                continue
            if b in (0xF0, 0xF7):
                p += 1
                ln2 = 0
                while True:
                    c = data[p]
                    p += 1
                    ln2 = (ln2 << 7) | (c & 0x7F)
                    if not c & 0x80:
                        break
                p += ln2
                continue
            if b & 0x80:
                status = b
                p += 1
            hi = status & 0xF0
            ch = status & 0x0F
            if hi in (0x80, 0x90, 0xA0, 0xB0, 0xE0):
                d1, d2 = data[p], data[p + 1]
                p += 2
                if hi == 0x90 and d2 > 0:
                    on[(ch, d1)].append(t)
                elif hi == 0x80 or (hi == 0x90 and d2 == 0):
                    if on[(ch, d1)]:
                        s = on[(ch, d1)].pop(0)
                        notes.append((tr, ch, d1, s, t - s))
            else:
                p += 1
        for (ch, d1), ss in on.items():
            for s in ss:
                notes.append((tr, ch, d1, s, None))
    return div, notes, keys


def norm_notes(div, notes):
    return collections.Counter(
        (fractions.Fraction(s, div), pitch) for _, _, pitch, s, _ in notes)


def norm_full(div, notes):
    return collections.Counter(
        (fractions.Fraction(s, div), pitch,
         fractions.Fraction(d, div) if d is not None else None)
        for _, _, pitch, s, d in notes)


def files(d, ext):
    out = {}
    for root, _, names in os.walk(d):
        for n in names:
            if n.endswith(ext):
                rel = os.path.relpath(os.path.join(root, n), d)
                out[rel] = os.path.join(root, n)
    return out


def candidates(tag, new, kind):
    """Published names that a new file may correspond to."""
    stem = new[: -len(kind)]
    out = [stem]
    m = re.match(r"^concerto-(\d)(?:-(.*))?$", stem)
    if tag == "vivaldi-o3" and m:
        n, rest = m.group(1), m.group(2)
        if rest is None:
            out.append(f"{n}/score")
        elif re.fullmatch(r"\d+", rest):
            out.append(f"{n}/score-{rest}")
        else:
            out.append(f"{n}/{rest}")
    if tag == "hallelujah":
        out.append(re.sub(r"^hallelujah", "combined-score", stem))
    if tag == "k130":
        out.append(re.sub(r"^k130(?=$|-\d)", "k130-score", stem))
    return out


def main():
    tag, newd, pubd, out = sys.argv[1:5]
    lines = []
    newm = files(os.path.join(newd, "mid"), ".mid")
    pubm = files(os.path.join(pubd, "mid"), ".mid")
    used = set()
    same = 0
    for new in sorted(newm):
        cand = [c + ".mid" for c in candidates(tag, new, ".mid")]
        pub = next((c for c in cand if c in pubm), None)
        div, notes, keys = read_midi(newm[new])
        bad = [k for k in keys if abs(k[2]) > 7]
        if pub is None:
            lines.append(f"{new}: no published file; {len(notes)} notes; keys {sorted(set(k[2] for k in keys))}")
            continue
        used.add(pub)
        pdiv, pnotes, pkeys = read_midi(pubm[pub])
        a, b = norm_notes(div, notes), norm_notes(pdiv, pnotes)
        fa, fb = norm_full(div, notes), norm_full(pdiv, pnotes)
        ok = a == b
        same += ok
        ndur = sum((fa - fb).values())
        msg = f"{new} <- {pub}: {len(notes)} notes vs {len(pnotes)}; pitch+onset {'same' if ok else 'DIFFER'}"
        if not ok:
            extra = sorted((a - b).items())[:8]
            missing = sorted((b - a).items())[:8]
            msg += f"; new only {sum((a - b).values())} e.g. {[(str(k[0]), k[1]) for k, _ in extra]}; published only {sum((b - a).values())} e.g. {[(str(k[0]), k[1]) for k, _ in missing]}"
        if ndur:
            ratios = collections.Counter()
            pd = {}
            for (s, p, d), c in fb.items():
                pd.setdefault((s, p), []).append(d)
            for (s, p, d), c in (fa - fb).items():
                o = pd.get((s, p))
                if o and d is not None and o[0]:
                    ratios[str(d / o[0])] += c
            msg += f"; lengths differ for {ndur} notes, new/published {dict(ratios.most_common(4))}"
        if bad:
            msg += f"; KEY SIGNATURES {sorted(set((k[2], k[3]) for k in bad))}"
        lines.append(msg)
    for pub in sorted(set(pubm) - used):
        lines.append(f"published only: {pub}")
    lines.append(f"{same} of {len(newm)} new MIDI files with the published pitches and onsets; {len(pubm)} published")
    open(os.path.join(out, "midi.txt"), "w").write("\n".join(lines) + "\n")

    plines = []
    for paper, suffix in (("a4", "-a4"), ("let", "-let")):
        newp = files(os.path.join(newd, "pdf", paper), ".pdf")
        pubp = files(os.path.join(pubd, "pdf", paper), ".pdf")
        for new in sorted(newp):
            doc = pymupdf.open(newp[new])
            n = doc.page_count
            r = doc[0].rect
            cand = [c + suffix + ".pdf" for c in candidates(tag, new, ".pdf")] + \
                [c + ".pdf" for c in candidates(tag, new, ".pdf")]
            pub = next((c for c in cand if c in pubp), None)
            if pub:
                m = pymupdf.open(pubp[pub]).page_count
                plines.append(f"{paper} {new}: {n} pages ({r.width:.1f}x{r.height:.1f} pt) <- {pub}: {m} pages; diff {n - m:+d}")
            else:
                plines.append(f"{paper} {new}: {n} pages ({r.width:.1f}x{r.height:.1f} pt); no published file")
        for pub in sorted(pubp):
            if not any(pub in [c + suffix + ".pdf" for c in candidates(tag, x, ".pdf")] + [c + ".pdf" for c in candidates(tag, x, ".pdf")] for x in newp):
                plines.append(f"{paper} published only: {pub}")
    open(os.path.join(out, "pages.txt"), "w").write("\n".join(plines) + "\n")


if __name__ == "__main__":
    main()
