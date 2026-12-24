# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: gen1.py REPO OUTDIR
#
# Writes OUTDIR/states1.json and OUTDIR/variants/*.diff for round 1 of the
# fix of #1178: each of the 46 pieces at da3996558 (h-), and variants at
# da3996558 that remove appearance code near contacts or spacing settings,
# for pieces with fingeringOrientations on top of its removal.
import os
import sys
import json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import patch, short

repo, out = sys.argv[1], sys.argv[2]
HEAD = "da3996558abee617f55b168df75504ed74edcdce"
here = os.path.dirname(os.path.abspath(__file__))
pieces = [l.strip() for l in open(os.path.join(here, "pieces.txt")) if l.strip()]
P = {short(p): p for p in pieces}
os.makedirs(os.path.join(out, "variants"), exist_ok=True)
states = []
for p in pieces:
    states.append(dict(state=f"h-{short(p)}", sha=HEAD, piece=p, patch="", parent="", head=True, pub=True))

FO = ("dl", r"^\s*\\set fingeringOrientations")
fo_pieces = ["brahms-vals3", "brahms-vals9", "diabeli.op149.1", "diabeli.op149.2"] + \
    [f"op149-{n}" for n in (3, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28)] + \
    [f"diabeli.op163.s{a}-{b}" for a in (1, 2) for b in (1, 2, 3, 4)]


def lyfile(s):
    p = P[s]
    if s.startswith("brahms"):
        return f"{s}.ly"
    return f"{s}.ly"


V = []  # (name, short piece, edits, parent state)


def add(name, s, edits, parent=None):
    V.append((name, s, edits, parent or f"h-{s}"))


for s in fo_pieces:
    add(f"fo-{s}", s, [(lyfile(s), [FO])])

# Direction marks of the marcatos that touch staff lines
for s, lines in (("op149-5", (71, 115)), ("op149-7", (190, 192)), ("op149-8", (282,)), ("op149-10", (116, 184, 186))):
    ops = [("sub", n, "^^", "-^") for n in lines]
    add(f"mdir-{s}", s, [(f"{s}.ly", ops)])
    if s in fo_pieces:
        add(f"mdir-fo-{s}", s, [(f"{s}.ly", ops + [FO])], f"v-fo-{s}")

# solace
p4, p5 = "solace-lys/partFour.ly", "solace-lys/partFive.ly"
SO = dict(
    dynoff34=[(p4, [("dln", 34, r"DynamicText\.extra-offset")])],
    rest60=[(p4, [("sub", 60, r"b16\rest", "r16")])],
    stemdown61=[(p4, [("sub", 61, r"\stemDown ", "")])],
    voicefour61=[(p4, [("sub", 61, r"\stemDown ", r"\voiceFour ")])],
    hshift90=[(p4, [("dln", 90, r"force-hshift = #1$")])],
    hshift135=[(p5, [("dln", 135, r"force-hshift = #-1\.5")])],
    tiedown137=[(p5, [("dln", 137, r"^\s*\\tieDown\s*$")])],
)
for k, e in SO.items():
    add(f"so-{k}", "solace", e)
add("so-all", "solace", [(p4, [("dln", 34, r"DynamicText\.extra-offset"), ("sub", 60, r"b16\rest", "r16"), ("dln", 90, r"force-hshift = #1$")]),
                         (p5, [("dln", 135, r"force-hshift = #-1\.5"), ("dln", 137, r"^\s*\\tieDown\s*$")])])

# maple: \stemUp of the right hand on the lower staff, and with it each
# layout setting of the piece
MP = [("sub", 47, r"\stemUp ", ""), ("sub", 92, r"\stemUp ", "")]
add("mp-stemup", "maple", [("maple.ly", MP)])
add("mp-voiceone", "maple", [("maple.ly", [("sub", 47, r"\stemUp ", r"\voiceOne "), ("sub", 92, r"\stemUp ", r"\voiceOne "),
                                           ("sub", 47, r"\stemNeutral", r"\oneVoice"), ("sub", 92, r"\stemNeutral", r"\oneVoice")])])
for k, op in (("tm", ("dl", r"^\s*top-margin = 15")), ("bm", ("dl", r"^\s*bottom-margin = 10")),
              ("minsys", ("dl", r"^\s*min-systems-per-page")), ("maxsys", ("dl", r"^\s*max-systems-per-page")),
              ("ssp", ("dl", r"^\s*system-system-spacing #'padding")), ("tpad", ("dl", r"TextScript\s+#'padding = #2")),
              ("brk", ("dl", r"^\s*\\break\s*$")), ("paper", ("blk", r"^\\paper \{", r"^\}"))):
    add(f"mp-stemup-{k}", "maple", [("maple.ly", MP + [op])], "v-mp-stemup")

# Chopin: manual beam of the run of bars 122 to 124
add("ch-beam", "chopin_valse_op64_no1", [("chopin_valse_op64_no1-lys/sec4.ly", [("sub", 191, "ef8[", "ef8"), ("sub", 194, r"c,\!]", r"c,\!")])])

# Mozart: global appearance code
k3, k4 = "MozartHornConcerto3", "MozartHornConcerto4"
add("kv3-dyn", k3, [("MozartHornConcerto3-lys/score.ly", [("dl", r"^\s*\\dynamic(Up|Down)\s*$")])])
add("kv3-rest", k3, [("MozartHornConcerto3-lys/score.ly", [("dl", r"^\s*\\with \{ \\override RestCollision")])])
add("kv3-dsa", k3, [("MozartHornConcerto3-lys/horn.ily", [("dl", r"DynamicText #'self-alignment-X")])])
add("kv4-dyn", k4, [("MozartHornConcerto4-lys/Score.ly", [("suball", r"\\dynamic(Up|Down) ", ""), ("dl", r"^\s*\\dynamic(Up|Down)\s*$")])])
add("kv4-rest", k4, [("MozartHornConcerto4-lys/Score.ly", [("dl", r"^\s*\\with \{ \\override RestCollision")])])
add("kv4-trill", k4, [("MozartHornConcerto4-lys/Score.ly", [("dl", r"TrillSpanner #'direction")])])
add("kv4-dsa", k4, [("MozartHornConcerto4-lys/HornMvtI.ily", [("dl", r"DynamicText #'self-alignment-X")])])
add("kv4-solo", k4, [("MozartHornConcerto4-lys/HornMvtIII.ily", [("suball", r"\^\\solo", r"-\\solo")])])

# Texts struck by bar lines: font formatting, and direction marks
D = "DiabelliA"
add("font-op149-8", "op149-8", [("op149-8.ly", [("sub", 50, r"\markup\bold\italic{dim.}", r"\markup{dim.}"), ("sub", 173, r"\markup\bold\italic{dim.}", r"\markup{dim.}")])])
add("font-op149-9", "op149-9", [("op149-9.ly", [("sub", 43, r"\markup\italic{rall.}", r"\markup{rall.}"), ("sub", 134, r"\markup\italic{rall.}", r"\markup{rall.}")])])
add("font-op149-16", "op149-16", [("op149-16.ly", [("sub", 400, r"\markup\italic{cresc.}", r"\markup{cresc.}"), ("sub", 526, r"\markup\italic{cresc.}", r"\markup{cresc.}")])])
add("font-dop163.s1-2", "diabeli.op163.s1-2", [("diabeli.op163.s1-2.ly", [("sub", n, r"\markup{\italic{dolce}}", r"\markup{dolce}") for n in (23, 31, 35)])])
add("font-dop163.s1-3", "diabeli.op163.s1-3", [("diabeli.op163.s1-3.ly", [("sub", n, r"\markup{\italic{cresc. poco a poco}}", r"\markup{cresc. poco a poco}") for n in (29, 162)])])
B = "beethoven_rondo_op129-lys"
add("font-op129", "beethoven_rondo_op129", [(f"{B}/pF.ly", [("sub", 306, r"\italic ", ""), ("sub", 341, r"\italic ", "")])])
add("dir-op149-14", "op149-14", [("op149-14.ly", [("sub", 232, r"_\markup", r"-\markup"), ("sub", 302, r"_\markup", r"-\markup")])])
add("dir-op149-16", "op149-16", [("op149-16.ly", [("sub", 401, r"_\markup", r"-\markup"), ("sub", 527, r"_\markup", r"-\markup")])])
add("dir-op149-6", "op149-6", [("op149-6.ly", [("sub", 262, r"_\markup", r"-\markup"), ("sub", 319, r"_\markup", r"-\markup")])])
add("dir-op149-8", "op149-8", [("op149-8.ly", [("sub", 50, r"_\markup", r"-\markup"), ("sub", 173, r"_\markup", r"-\markup")])])
add("dir-op149-9", "op149-9", [("op149-9.ly", [("sub", 43, r"_\markup", r"-\markup"), ("sub", 134, r"_\markup", r"-\markup")])])
add("dir-op129", "beethoven_rondo_op129", [(f"{B}/pF.ly", [("sub", 306, r"_\markup", r"-\markup"), ("sub", 341, r"_\markup", r"-\markup"),
                                                          ("sub", 347, r"s_\ff", r"s-\ff")]),
                                           (f"{B}/pD.ly", [("sub", 258, r"s8_\deprecatedcresc", r"s8-\deprecatedcresc")])])

# Spacing and layout settings, one at a time and in combinations, on top
# of the removal of fingeringOrientations where the piece sets it
SGD = ("dl", r"^\s*\\override StaffGrouper #'staff-staff-spacing #'basic-distance")
SGP = ("dl", r"^\s*\\override StaffGrouper #'staff-staff-spacing #'padding")
SSP = ("blk", r"^\s*system-system-spacing =", r"stretchability")
MSPB = ("blk", r"^\s*markup-system-spacing =", r"stretchability")
MSP = ("dl", r"^\s*markup-system-spacing #'padding")
TM = ("dl", r"^\s*top-margin = #")
OTT = ("dl", r"^\s*\\override Score\.OttavaBracket\s+#'padding")
PB = ("dl", r"^\s*\\pageBreak\s*$")
SBD = ("dl", r"base-shortest-duration")
BM = ("dl", r"^\s*bottom-margin = 1\\cm")
BB = ("dl", r"^\s*breakbefore = ##t")
SP = {
    "diabeli.op149.1": dict(sgd=[SGD], ssp=[SSP], msp=[MSPB], tm=[TM], sgp=[SGP], ott=[OTT], pb=[PB], **{"sgd-ssp": [SGD, SSP]}),
    "diabeli.op149.2": dict(sgd=[SGD], ssp=[SSP], msp=[MSPB], tm=[TM], sgp=[SGP], ott=[OTT], pb=[PB], **{"sgd-ssp": [SGD, SSP]}),
    "op149-3": dict(sgd=[SGD], ssp=[SSP], msp=[MSPB], tm=[TM], sgp=[SGP], ott=[OTT], **{"sgd-ssp": [SGD, SSP], "sgd-sgp": [SGD, SGP],
                                                                                    "sgd-ssp-sgp": [SGD, SSP, SGP], "sgd-ssp-msp": [SGD, SSP, MSPB]}),
    "op149-4": dict(sgd=[SGD], ssp=[SSP], msp=[MSPB], tm=[TM], ott=[OTT], pb=[PB], **{"sgd-ssp": [SGD, SSP]}),
    "op149-7": dict(sgp=[SGP], msp=[MSP], ott=[OTT], **{"sgp-msp": [SGP, MSP]}),
    "op149-16": dict(sgp=[SGP], msp=[MSP], ott=[OTT], **{"sgp-msp": [SGP, MSP]}),
    "op149-17": dict(sgp=[SGP], msp=[MSP], ott=[OTT]),
    "op149-20": dict(sgd=[SGD], sgp=[SGP], msp=[MSP], sbd=[SBD], ott=[OTT], **{"sgd-sgp": [SGD, SGP], "sgd-msp": [SGD, MSP]}),
    "op149-21": dict(sgp=[SGP], ott=[OTT]),
    "op149-22": dict(sgp=[SGP], msp=[MSP], ott=[OTT]),
    "op149-23": dict(sgd=[SGD], sgp=[SGP], msp=[MSP], ott=[OTT], bm=[BM], **{"sgd-sgp": [SGD, SGP], "sgd-msp": [SGD, MSP]}),
    "op149-25": dict(sgp=[SGP], msp=[MSP], ott=[OTT]),
    "diabeli.op163.s1-1": dict(ott=[OTT], bb=[BB]),
    "diabeli.op163.s1-2": dict(ott=[OTT], bb=[BB]),
}
for s, items in SP.items():
    base = [FO] if s in fo_pieces else []
    par = f"v-fo-{s}" if base else None
    for k, ops in items.items():
        add(f"sp-{s}-{k}", s, [(lyfile(s), base + ops)], par)

# Beethoven: the settings of \paper, the staff size, and minimum-distance
m129 = f"{B}/beethoven_rondo_op129.ly"
O = dict(tm=("dl", r"^\s*top-margin = 8"), bm=("dl", r"^\s*bottom-margin = 9"), lw=("dl", r"^\s*line-width = 192"),
         tmk=("dl", r"^\s*top-markup-spacing"), msp=("dl", r"^\s*markup-system-spacing"),
         ssd=("dl", r"^\s*system-system-spacing\.basic-distance"), tsp=("dl", r"^\s*top-system-spacing"),
         min=("dl", r"staff-staff-spacing\.minimum-distance = #12"), size=("dl", r"^#\(set-global-staff-size 16\)"),
         paper=("blk", r"^\\paper \{", r"^\}"))
keys = ["tm", "bm", "lw", "tmk", "msp", "ssd", "tsp", "min", "size", "paper"]
combos = [[k] for k in keys]
combos += [["ssd", k] for k in keys if k not in ("ssd", "paper")]
combos += [["min", k] for k in keys if k not in ("ssd", "min", "paper")]
combos += [["ssd", "min", k] for k in keys if k not in ("ssd", "min", "paper")]
combos += [["paper", "min"], ["paper", "size"]]
for c in combos:
    add("op129-" + "-".join(c), "beethoven_rondo_op129", [(m129, [O[k] for k in c])])

# Mozart: settings of the paper
s3 = "MozartHornConcerto3-lys/score.ly"
d3 = "MozartHornConcerto3-lys/defs.ily"
SI, SZ = ("dl", r"^\s*short-indent = 5"), ("dl", r"^#\(set-global-staff-size 16\)")
RLB = ("dl", r"^\s*ragged-last-bottom = ##f")
for k, e in (("si", [(s3, [SI])]), ("size", [(s3, [SZ])]), ("rlb", [(d3, [RLB])]), ("si-size", [(s3, [SI, SZ])]),
             ("si-rlb", [(s3, [SI]), (d3, [RLB])]), ("size-rlb", [(s3, [SZ]), (d3, [RLB])]),
             ("si-size-rlb", [(s3, [SI, SZ]), (d3, [RLB])])):
    add(f"kv3-{k}", k3, e)
s4, p4i = "MozartHornConcerto4-lys/Score.ly", "MozartHornConcerto4-lys/part.ily"
PB1 = ("first",)
for k, e in (("size", [(s4, [SZ])]), ("rlb", [(s4, [RLB])]), ("prlb", [(p4i, [RLB])]), ("pb", [(s4, [PB])]),
             ("size-rlb", [(s4, [SZ, RLB])]), ("size-pb", [(s4, [SZ, PB])]), ("rlb-pb", [(s4, [RLB, PB])]),
             ("size-rlb-pb", [(s4, [SZ, RLB, PB])])):
    add(f"kv4-{k}", k4, e)

for name, s, edits, parent in V:
    d = patch(repo, HEAD, P[s], edits)
    open(os.path.join(out, "variants", f"{name}.diff"), "w").write(d)
    states.append(dict(state=f"v-{name}", sha=HEAD, piece=P[s], patch=f"variants/{name}.diff", parent=parent, head=False, pub=False))
json.dump(states, open(os.path.join(out, "states1.json"), "w"), indent=1)
print(len(states), "states")
