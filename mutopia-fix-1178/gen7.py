# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: gen7.py REPO BASE HEAD OUTDIR
#
# Writes OUTDIR/states7.json, OUTDIR/commits7/*.diff, and
# OUTDIR/variants7/*.diff for round 7 of the fix of #1178, after the rule
# that only code acting directly on a problem is removed: each of the
# pieces whose commits changed, at each commit of BASE..HEAD that changes
# it, and the subsets of the page and system spacing settings of the
# pieces with spacing commits whose state before them changed, at the
# parent of that commit.  Patches are diffs of the piece from PATCHBASE.
import os
import sys
import json
import difflib
import itertools
import subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import apply_ops

repo, base, head, out = sys.argv[1:5]
PATCHBASE = "515a2f7a355b4951dea602e654bccf82e32a3d27"
PIECES = ["DiabelliA/O149/" + p for p in (
    "diabeli.op149.1", "diabeli.op149.2", "op149-3", "op149-7", "op149-10", "op149-13", "op149-19",
    "op149-20", "op149-21", "op149-22", "op149-23", "op149-24", "op149-25", "op149-26", "op149-27",
    "op149-28")] + ["DiabelliA/O163/diabeli.op163." + p for p in ("s1-1", "s1-2", "s1-3", "s1-4", "s2-2")]
SGD = ("dl", r"^\s*\\override StaffGrouper #'staff-staff-spacing #'basic-distance")
SGP = ("dl", r"^\s*\\override StaffGrouper #'staff-staff-spacing #'padding")
SSP = ("blk", r"^\s*system-system-spacing =", r"stretchability")
MSPB = ("blk", r"^\s*markup-system-spacing =", r"stretchability")
MSP = ("dl", r"^\s*markup-system-spacing #'padding")
TM = ("dl", r"^\s*top-margin = #")
PB = ("dl", r"^\s*\\pageBreak\s*$")
ORDER = ["sgd", "ssp", "msp", "tm", "sgp", "pb"]
SP = {
    "diabeli.op149.1": dict(sgd=SGD, ssp=SSP, msp=MSPB, tm=TM, sgp=SGP, pb=PB),
    "diabeli.op149.2": dict(sgd=SGD, ssp=SSP, msp=MSPB, tm=TM, sgp=SGP, pb=PB),
    "op149-3": dict(sgd=SGD, ssp=SSP, msp=MSPB, tm=TM, sgp=SGP),
    "op149-7": dict(msp=MSP, sgp=SGP),
    "op149-20": dict(sgd=SGD, msp=MSP, sgp=SGP),
    "op149-21": dict(sgp=SGP),
    "op149-25": dict(msp=MSP, sgp=SGP),
}


def git(*a):
    return subprocess.run(["git", "-C", repo, *a], check=True, capture_output=True, text=True).stdout


def lines(sha, path):
    return git("show", f"{sha}:{path}").splitlines(keepends=True)


commits = git("rev-list", "--reverse", f"{base}..{head}").split()
index = [dict(n=n, sha=c, subject=git("log", "-1", "--format=%s", c).strip(),
              files=git("diff-tree", "--no-commit-id", "--name-only", "-r", c).split())
         for n, c in enumerate(commits, 1)]
for d in ("commits7", "variants7"):
    os.makedirs(os.path.join(out, d), exist_ok=True)
states = []
for p in PIECES:
    short = p.rsplit("/", 1)[1]
    prev = ""
    mine = [e for e in index if e["n"] == 1 or any(f.startswith(f"ftp/{p}/") for f in e["files"])]
    for e in mine:
        name = f"c{e['n']:02d}-{short}"
        d = git("diff", "--binary", PATCHBASE, e["sha"], "--", f"ftp/{p}")
        open(os.path.join(out, "commits7", f"{name}.diff"), "w").write(d)
        states.append(dict(state=name, sha=PATCHBASE, piece=p, patch=f"commits7/{name}.diff" if d else "",
                           parent=prev, head=e is mine[-1], pub=e is mine[-1], commit=e["sha"], n=e["n"]))
        prev = name
    if short in SP:
        # The spacing commit is the last commit of the piece; its parent state is the one before
        sp = mine[-1]
        par = states[-2]
        f = f"ftp/{p}/{short}.ly"
        old = lines(PATCHBASE, f)
        at = lines(par["commit"], f)
        ops = SP[short]
        keys = [k for k in ORDER if k in ops]
        for n in range(1, len(keys) + 1):
            for c in itertools.combinations(keys, n):
                k = "-".join(c)
                new = apply_ops(at, [ops[x] for x in c], f)
                if new == at:
                    raise SystemExit(f"{f} {k}: no change")
                vname = f"sp7-{short}-{k}"
                open(os.path.join(out, "variants7", f"{vname}.diff"), "w").write(
                    "".join(difflib.unified_diff(old, new, f"a/{f}", f"b/{f}")))
                states.append(dict(state=f"v7-{short}-{k}", sha=PATCHBASE, piece=p, patch=f"variants7/{vname}.diff",
                                   parent=par["state"], head=False, pub=False, commit=par["commit"], n=0))
json.dump(states, open(os.path.join(out, "states7.json"), "w"), indent=1)
json.dump(index, open(os.path.join(out, "commits7.json"), "w"), indent=1)
print(len(commits), "commits,", len(states), "states,", sum(1 for s in states if s["n"] == 0), "variants")
