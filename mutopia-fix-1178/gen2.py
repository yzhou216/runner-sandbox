# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: gen2.py REPO OUTDIR
#
# Writes OUTDIR/states2.json and OUTDIR/variants/*.diff for round 2 of the
# fix of #1178, at da3996558: the subsets of the spacing settings of
# op149-3, diabeli.op149.1, and op149-25 that round 1 did not engrave, on
# top of the removal of fingeringOrientations, and each layout setting of
# maple on top of \voiceOne for the right hand on the lower staff.
import os
import sys
import json
import itertools
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import patch

repo, out = sys.argv[1], sys.argv[2]
HEAD = "da3996558abee617f55b168df75504ed74edcdce"
os.makedirs(os.path.join(out, "variants"), exist_ok=True)
FO = ("dl", r"^\s*\\set fingeringOrientations")
SGD = ("dl", r"^\s*\\override StaffGrouper #'staff-staff-spacing #'basic-distance")
SGP = ("dl", r"^\s*\\override StaffGrouper #'staff-staff-spacing #'padding")
SSP = ("blk", r"^\s*system-system-spacing =", r"stretchability")
MSPB = ("blk", r"^\s*markup-system-spacing =", r"stretchability")
MSP = ("dl", r"^\s*markup-system-spacing #'padding")
TM = ("dl", r"^\s*top-margin = #")
OTT = ("dl", r"^\s*\\override Score\.OttavaBracket\s+#'padding")
PB = ("dl", r"^\s*\\pageBreak\s*$")
ORDER = ["sgd", "ssp", "msp", "tm", "sgp", "ott", "pb"]
states = []


def add(name, piece, edits, parent, pub=False):
    d = patch(repo, HEAD, piece, edits)
    open(os.path.join(out, "variants", f"{name}.diff"), "w").write(d)
    states.append(dict(state=f"v-{name}", sha=HEAD, piece=piece, patch=f"variants/{name}.diff", parent=parent, head=False, pub=pub))


def base(name, piece, f, ops):
    add(name, piece, [(f, ops)], "")


def subsets(s, piece, f, ops, tested, maxsize=None):
    keys = [k for k in ORDER if k in ops]
    for n in range(1, len(keys) + 1):
        if maxsize and n > maxsize and n != len(keys):
            continue
        for c in itertools.combinations(keys, n):
            k = "-".join(c)
            if k in tested:
                continue
            add(f"sp2-{s}-{k}", piece, [(f, [FO] + [ops[x] for x in c])], f"v-fo-{s}")


# Parents, engraved again in this run
base("fo-op149-3", "DiabelliA/O149/op149-3", "op149-3.ly", [FO])
base("fo-diabeli.op149.1", "DiabelliA/O149/diabeli.op149.1", "diabeli.op149.1.ly", [FO])
base("fo-op149-25", "DiabelliA/O149/op149-25", "op149-25.ly", [FO])

T1 = {"sgd", "ssp", "msp", "tm", "sgp", "ott"}
subsets("op149-3", "DiabelliA/O149/op149-3", "op149-3.ly",
        dict(sgd=SGD, ssp=SSP, msp=MSPB, tm=TM, sgp=SGP, ott=OTT),
        T1 | {"sgd-ssp", "sgd-sgp", "sgd-ssp-sgp", "sgd-ssp-msp"})
# diabeli.op149.1: every pair, the triples with sgd and ssp, and all seven
ops1 = dict(sgd=SGD, ssp=SSP, msp=MSPB, tm=TM, sgp=SGP, ott=OTT, pb=PB)
tested1 = {"sgd", "ssp", "msp", "tm", "sgp", "ott", "pb", "sgd-ssp"}
for n in (2, 3, 7):
    for c in itertools.combinations([k for k in ORDER if k in ops1], n):
        k = "-".join(c)
        if k in tested1 or (n == 3 and not {"sgd", "ssp"} <= set(c)):
            continue
        add(f"sp2-diabeli.op149.1-{k}", "DiabelliA/O149/diabeli.op149.1",
            [("diabeli.op149.1.ly", [FO] + [ops1[x] for x in c])], "v-fo-diabeli.op149.1")
subsets("op149-25", "DiabelliA/O149/op149-25", "op149-25.ly", dict(sgp=SGP, msp=MSP, ott=OTT), {"sgp", "msp", "ott"})

# maple: \voiceOne in place of \stemUp, and with it each layout setting
MV = [("sub", 47, r"\stemUp ", r"\voiceOne "), ("sub", 92, r"\stemUp ", r"\voiceOne "),
      ("sub", 47, r"\stemNeutral", r"\oneVoice"), ("sub", 92, r"\stemNeutral", r"\oneVoice")]
add("mp-voiceone", "JoplinS/maple", [("maple.ly", MV)], "")
for k, op in (("tm", ("dl", r"^\s*top-margin = 15")), ("bm", ("dl", r"^\s*bottom-margin = 10")),
              ("minsys", ("dl", r"^\s*min-systems-per-page")), ("maxsys", ("dl", r"^\s*max-systems-per-page")),
              ("ssp", ("dl", r"^\s*system-system-spacing #'padding")), ("tpad", ("dl", r"TextScript\s+#'padding = #2")),
              ("brk", ("dl", r"^\s*\\break\s*$")), ("paper", ("blk", r"^\\paper \{", r"^\}"))):
    add(f"mp-voiceone-{k}", "JoplinS/maple", [("maple.ly", MV + [op])], "v-mp-voiceone")

json.dump(states, open(os.path.join(out, "states2.json"), "w"), indent=1)
print(len(states))
