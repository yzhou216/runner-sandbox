# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Sort the contacts of scan.py into normal contacts and collisions.

Usage: classify.py OUTDIR SCAN.tsv...

A contact is normal only where notation puts ink on ink: an object of the
staff on its staff lines, a note head and its stem, a stem and its beam
or flag, ledger lines and the note heads and stems they belong to, the
note heads of one stem, unisons that LilyPond merges (same extent), slur
ends at the stem of a bound note, bar lines and span bars, and the
system start delimiters.  Digits and string numbers whose centre lies inside a
staff may cross its inner lines; one that reaches an outer line counts from
inside as from outside.  Ties may touch their own note heads.  Two note
heads a second apart that stand side by side, as on the two sides of a stem,
are normal, and so are ties, slurs, and other spanners (hairpins, text
spanner dashes, pedal brackets, trill and ottava lines) that cross bar lines
or span bars; the text of a text spanner is not, and a contact of a text
spanner taller than 0.8 points is taken as its text.  Every other contact is a collision, with no area
threshold.  Slurs, phrasing slurs, and ties are classes of their own.

Writes OUTDIR/collisions.tsv (one line per collision), counts.tsv (per
PDF, class pair, and verdict), edges.tsv (ink past the page edge),
staffs.tsv (right ends of staves per PDF), layout.tsv, and unknown.tsv.
"""
import collections
import os
import re
import sys

TMP = re.compile(r"^.*/tmp\.[A-Za-z0-9]+/ly/[^/]+/")

STAFF_OK = {
    "NoteHead", "Rest", "Accidental", "AccidentalCautionary", "AccidentalSuggestion",
    "Clef", "CueClef", "CueEndClef", "ClefModifier", "KeySignature", "KeyCancellation",
    "TimeSignature", "BarLine", "Stem", "StemStub", "Beam", "Flag", "LedgerLineSpanner",
    "Slur", "PhrasingSlur", "Tie", "LaissezVibrerTie", "RepeatTie", "Arpeggio",
    "MultiMeasureRest", "BreathingSign", "Glissando", "StemTremolo", "SpanBar",
    "SystemStartBar", "SystemStartBrace", "SystemStartBracket", "SystemStartSquare",
    "TrillPitchHead", "TrillPitchAccidental", "ClusterSpanner", "Custos",
    "VoiceFollower", "DurationLine", "Caesura", "Divisio", "GridLine",
}
# Classes that may cross the lines of another staff
CROSS_OK = {"Stem", "Beam", "Slur", "PhrasingSlur", "Tie", "VoiceFollower", "Glissando",
            "Arpeggio", "SpanBar", "SystemStartBar", "SystemStartBrace",
            "SystemStartBracket", "SystemStartSquare", "BarLine"}
DIGITS = {"Fingering", "StringNumber", "TupletNumber", "StrokeFinger"}
SYSTEM_START = {"SystemStartBar", "SystemStartBrace", "SystemStartBracket", "SystemStartSquare"}
CURVES = {"Slur", "PhrasingSlur", "Tie", "LaissezVibrerTie", "RepeatTie"}
SPANNERS = CURVES | {"Hairpin", "DynamicTextSpanner", "TextSpanner", "TrillSpanner",
                     "OttavaBracket", "PianoPedalBracket", "Glissando", "VoiceFollower",
                     "TupletBracket", "LigatureBracket", "HorizontalBracket", "VoltaBracket",
                     "BassFigureContinuation", "LyricExtender", "DurationLine"}


def grob(fields):
    s, name, origin, vag, xp, yp, r1, r2 = fields[:8]
    x0, y0, x1, y1 = (float(v) for v in fields[8:12])
    return dict(s=s, name=name, origin=TMP.sub("", origin), vag=vag, xp=xp, yp=yp, r1=r1, r2=r2,
                ext=(x0, y0, x1, y1))


def verdict(a, b, box=None):
    na, nb = a["name"], b["name"]
    pair = {na, nb}
    if na == "Page" and nb == "Page":
        return "normal:page-page"
    if "StaffSymbol" in pair and len(pair) == 2:
        other, staff = (a, b) if nb == "StaffSymbol" else (b, a)
        on = other["name"]
        if on in DIGITS:
            # Digits inside the staff may cross its lines; a digit whose
            # centre lies outside the staff, as on an outer line from
            # outside, is a collision
            cy = (other["ext"][1] + other["ext"][3]) / 2
            if staff["ext"][1] <= cy <= staff["ext"][3]:
                # Inside the staff, a digit may cross the inner lines only
                tol = (staff["ext"][3] - staff["ext"][1]) / 16
                if box and (box[1] <= staff["ext"][1] + tol or box[3] >= staff["ext"][3] - tol):
                    return None
                return "normal:digits-in-staff"
            return None
        if on in STAFF_OK and (on in CROSS_OK or other["vag"] == staff["vag"]):
            return "normal:on-staff"
        return None
    if pair == {"NoteHead", "Stem"}:
        h, st = (a, b) if na == "NoteHead" else (b, a)
        return "normal:head-stem" if h["r1"] == st["s"] else None
    if pair == {"Stem", "Beam"}:
        st, bm = (a, b) if na == "Stem" else (b, a)
        return "normal:stem-beam" if st["r1"] == bm["s"] else None
    if pair == {"Stem", "Flag"}:
        st, fl = (a, b) if na == "Stem" else (b, a)
        return "normal:stem-flag" if fl["xp"] == st["s"] else None
    if pair == {"Stem", "StemTremolo"} or pair == {"Beam", "StemTremolo"}:
        return "normal:tremolo"
    if "LedgerLineSpanner" in pair and len(pair) == 2:
        other = a if nb == "LedgerLineSpanner" else b
        if other["name"] in ("NoteHead", "Stem", "TrillPitchHead"):
            return "normal:ledger"
        return None
    if na == nb == "NoteHead":
        if a["r1"] != "0" and a["r1"] == b["r1"]:
            return "normal:chord"
        if all(abs(p - q) < 0.05 for p, q in zip(a["ext"], b["ext"])):
            return "normal:merged"
        # Heads a third apart in one column, as in a chord
        if abs(a["ext"][0] - b["ext"][0]) < 0.05 and abs(a["ext"][2] - b["ext"][2]) < 0.05:
            h = min(a["ext"][3] - a["ext"][1], b["ext"][3] - b["ext"][1])
            overlap = min(a["ext"][3], b["ext"][3]) - max(a["ext"][1], b["ext"][1])
            if overlap < 0.25 * h:
                return "normal:column-third"
        # Heads a second apart side by side, as on the two sides of a stem
        h = min(a["ext"][3] - a["ext"][1], b["ext"][3] - b["ext"][1])
        w = min(a["ext"][2] - a["ext"][0], b["ext"][2] - b["ext"][0])
        dy = abs((a["ext"][1] + a["ext"][3]) / 2 - (b["ext"][1] + b["ext"][3]) / 2)
        ox = min(a["ext"][2], b["ext"][2]) - max(a["ext"][0], b["ext"][0])
        if 0.3 * h <= dy <= 0.7 * h and ox < 0.35 * w:
            return "normal:second"
        return None
    if pair & SPANNERS and pair & {"BarLine", "SpanBar"} and len(pair) == 2:
        # The text of a text spanner is not a line: only a contact no taller
        # than a dash (0.8 points) is the line crossing the bar line
        if pair & {"DynamicTextSpanner", "TextSpanner"} and box and box[3] - box[1] > 0.8:
            return None
        return "normal:spanner-crosses-bar-line"
    if na == nb and na in ("Dots", "Stem", "Flag", "Rest", "Accidental") and all(abs(p - q) < 0.05 for p, q in zip(a["ext"], b["ext"])):
        return "normal:merged"
    if pair == {"Tie", "NoteHead"}:
        t, h = (a, b) if na == "Tie" else (b, a)
        if h["s"] in (t["r1"], t["r2"]):
            return "normal:tie-own-head"
        return None
    if pair & {"Slur", "PhrasingSlur"} and "Stem" in pair and len(pair) == 2:
        sl, st = (a, b) if nb == "Stem" else (b, a)
        if st["s"] in (sl["r1"], sl["r2"]):
            return "normal:slur-end-stem"
        return None
    if pair <= ({"BarLine", "SpanBar"} | SYSTEM_START) and pair & ({"SpanBar"} | SYSTEM_START):
        return "normal:bar-delimiter"
    if pair == {"BarLine"}:
        return "normal:bar-delimiter"
    return None


def main():
    outdir = sys.argv[1]
    os.makedirs(outdir, exist_ok=True)
    counts = collections.Counter()
    coll = open(os.path.join(outdir, "collisions.tsv"), "w", encoding="utf-8")
    edges = open(os.path.join(outdir, "edges.tsv"), "w", encoding="utf-8")
    layout = open(os.path.join(outdir, "layout.tsv"), "w", encoding="utf-8")
    unknown = open(os.path.join(outdir, "unknown.tsv"), "w", encoding="utf-8")
    staffs = collections.defaultdict(list)
    sizes = {}
    for path in sys.argv[2:]:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                r = line.rstrip("\n").split("\t")
                kind = r[0]
                if kind == "C":
                    label, page, area = r[1], r[2], r[3]
                    box = r[4:8]
                    kinds = r[8]
                    a, b = grob(r[9:21]), grob(r[21:33])
                    if a["name"] > b["name"]:
                        a, b = b, a
                    v = verdict(a, b, [float(x) for x in box])
                    pdf = label
                    counts[(pdf, a["name"], b["name"], v or "collision")] += 1
                    if v is None:
                        rel = "same-event" if a["origin"] == b["origin"] and a["origin"] != "-" else "-"
                        coll.write("\t".join([pdf, page, a["name"], a["origin"], b["name"], b["origin"], area] + box
                                             + [kinds, a["s"], b["s"], rel]) + "\n")
                elif kind == "E":
                    edges.write("\t".join(r[1:3] + r[3:7] + [r[8], TMP.sub("", r[9])]) + "\n")
                elif kind == "S":
                    staffs[r[1]].append((r[2], float(r[3]), float(r[5]), r[9]))
                elif kind == "P":
                    sizes[(r[1], r[2])] = (float(r[3]), float(r[4]))
                elif kind == "L":
                    layout.write("\t".join(r[1:]) + "\n")
                elif kind == "U":
                    unknown.write("\t".join(r[1:]) + "\n")
    with open(os.path.join(outdir, "counts.tsv"), "w", encoding="utf-8") as f:
        for (pdf, x, y, v), n in sorted(counts.items()):
            f.write(f"{pdf}\t{x}\t{y}\t{v}\t{n}\n")
    with open(os.path.join(outdir, "staffs.tsv"), "w", encoding="utf-8") as f:
        for pdf, rows in sorted(staffs.items()):
            ends = collections.Counter(round(x1, 1) for _, _, x1, _ in rows)
            common = ends.most_common(1)[0][0]
            for page, x0, x1, origin in rows:
                w, h = sizes.get((pdf, page), (0, 0))
                if x1 > common + 0.5 or x0 < 0 or x1 > w:
                    f.write(f"{pdf}\t{page}\t{x0:.2f}\t{x1:.2f}\tcommon end {common}\tpage width {w}\n")


if __name__ == "__main__":
    main()
