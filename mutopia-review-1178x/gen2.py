# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: gen2.py REPO OUTDIR
# Writes OUTDIR/states2.json and OUTDIR/variants/*.diff for run 2 of the
# review of #1178: combined removals, fingering-orientation removals, and
# each piece at the head with point-and-click links.  Parents name states
# of run 1 (states.json).
import sys, os, re, json, subprocess, difflib
here = os.path.dirname(os.path.abspath(__file__))
sys.argv = [sys.argv[0], sys.argv[1], sys.argv[2]]
repo, out = sys.argv[1], sys.argv[2]
G = {"__file__": os.path.join(here, "gen.py")}
src = open(os.path.join(here, "gen.py")).read()
# Reuse the helpers and constants of gen.py without its variant loop
exec(src.split("# Variants: name, commit key")[0], G)
exec("def apply" + src.split("def apply")[1].split("for name, key, piece, edits in V:")[0], G)
C, short, git, apply, states1 = G["C"], G["short"], G["git"], G["apply"], G["states"]
O149 = "DiabelliA/O149"
MSP = r"^\s*markup-system-spacing #'padding"
SGP = r"StaffGrouper #'staff-staff-spacing #'padding"
SGD = r"StaffGrouper #'staff-staff-spacing #'basic-distance"
SBD = r"base-shortest-duration"
MSPB = (r"^\s*markup-system-spacing =", r"stretchability")
SSPB = (r"^\s*system-system-spacing =", r"stretchability")
FO = r"^\s*\\set fingeringOrientations"
V = []
for p, items in (
    ("diabeli.op149.1", {"sgd-ssp": [SGD, SSPB], "sgd-ssp-msp": [SGD, SSPB, MSPB]}),
    ("diabeli.op149.2", {"sgd-ssp": [SGD, SSPB], "sgd-ssp-msp": [SGD, SSPB, MSPB]}),
    ("op149-3", {"sgd-ssp": [SGD, SSPB], "sgd-ssp-msp": [SGD, SSPB, MSPB]}),
    ("op149-4", {"sgd-ssp": [SGD, SSPB], "sgd-ssp-msp": [SGD, SSPB, MSPB]}),
    ("op149-20", {"sgd-sgp": [SGD, SGP], "sgd-msp": [SGD, MSP], "sgd-sbd": [SGD, SBD]}),
    ("op149-23", {"sgd-sgp": [SGD, SGP], "sgd-msp": [SGD, MSP]}),
    ("op149-7", {"sgp-msp": [SGP, MSP]}),
    ("op149-16", {"sgp-msp": [SGP, MSP]}),
):
    for name, dels in items.items():
        V.append((f"{short(O149 + '/' + p)}-{name}", "u", f"{O149}/{p}", [(f"{p}.ly", dels)]))
for p in ("op149-12", "op149-15", "op149-16", "op149-17", "op149-19", "op149-20", "op149-23", "op149-24", "op149-25"):
    V.append((f"{p}-nofo", "u", f"{O149}/{p}", [(f"{p}.ly", [FO])]))
V.append(("op149-6-nofo", "c6", f"{O149}/op149-6", [("op149-6.ly", [FO])]))
V.append(("dop163.s1-4-nofo", "u", "DiabelliA/O163/diabeli.op163.s1-4", [("diabeli.op163.s1-4.ly", [FO])]))
op129 = "BeethovenLv/O129/beethoven_rondo_op129"
m129 = "beethoven_rondo_op129-lys/beethoven_rondo_op129.ly"
P129 = dict(tm=r"^\s*top-margin = 8", bm=r"^\s*bottom-margin = 9", lw=r"^\s*line-width = 192", tmk=r"^\s*top-markup-spacing",
            msp=r"^\s*markup-system-spacing", tsp=r"^\s*top-system-spacing", ssd=r"^\s*system-system-spacing")
for k in ("tm", "bm", "lw", "tmk", "msp", "tsp"):
    V.append((f"op129-{k}", "u", op129, [(m129, [P129[k]])]))
    V.append((f"op129-ssd-{k}", "u", op129, [(m129, [P129["ssd"], P129[k]])]))
kv447 = "MozartWA/KV447/MozartHornConcerto3"
kv495 = "MozartWA/KV495/MozartHornConcerto4"
SI, SZ, RLB = r"short-indent = 5", r"^#\(set-global-staff-size 16\)", r"ragged-last-bottom = ##f"
PB = r"^\s*\\pageBreak\s*$"
V += [
    ("kvhc3-si-size", "t", kv447, [("MozartHornConcerto3-lys/score.ly", [SI, SZ])]),
    ("kvhc3-si-rlb", "t", kv447, [("MozartHornConcerto3-lys/score.ly", [SI]), ("MozartHornConcerto3-lys/defs.ily", [RLB])]),
    ("kvhc3-size-rlb", "t", kv447, [("MozartHornConcerto3-lys/score.ly", [SZ]), ("MozartHornConcerto3-lys/defs.ily", [RLB])]),
    ("kvhc3-si-size-rlb", "t", kv447, [("MozartHornConcerto3-lys/score.ly", [SI, SZ]), ("MozartHornConcerto3-lys/defs.ily", [RLB])]),
    ("kvhc4h-size-pb1", "kv", kv495, [("MozartHornConcerto4-lys/Score.ly", [SZ, ("first", PB)])]),
    ("kvhc4h-size-pb2", "kv", kv495, [("MozartHornConcerto4-lys/Score.ly", [SZ, ("second", PB)])]),
    ("kvhc4h-pb1-pb2", "kv", kv495, [("MozartHornConcerto4-lys/Score.ly", [PB])]),
    ("kvhc4h-all", "kv", kv495, [("MozartHornConcerto4-lys/Score.ly", [SZ, PB, RLB])]),
]
os.makedirs(os.path.join(out, "variants"), exist_ok=True)
states = []
order = list(C.values())
for name, key, piece, edits in V:
    sha = C[key]
    patch = []
    for f, dels in edits:
        path = f"ftp/{piece}/{f}"
        old = git("show", f"{sha}:{path}").splitlines(keepends=True)
        new = apply(old, dels, path)
        patch += difflib.unified_diff(old, new, f"a/{path}", f"b/{path}")
    open(os.path.join(out, "variants", f"{name}.diff"), "w").writelines(patch)
    cands = [s for s in states1 if s["piece"] == piece and s["kind"] == "commit" and order.index(s["sha"]) <= order.index(sha)]
    states.append(dict(state=f"v-{name}", sha=sha, piece=piece, kind="variant", parent=cands[-1]["state"],
                       patch=f"variants/{name}.diff", head=False, pnc=False))
for s in states1:
    if s["head"]:
        states.append(dict(state="h-" + s["state"], sha=C["kv"], piece=s["piece"], kind="pnc", parent=s["state"],
                           patch="", head=False, pnc=True))
json.dump(states, open(os.path.join(out, "states2.json"), "w"), indent=1)
print(len(states), "states")
