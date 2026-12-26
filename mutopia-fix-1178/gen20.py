# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: gen20.py REPO BASE HEAD CONFIG.json OUTDIR
#
# Writes OUTDIR/states20.json, OUTDIR/commits20/*.diff, and
# OUTDIR/variants20/*.diff for round 20 of the fix of #1178.  For each
# piece of pieces.txt, a state at each commit of BASE..HEAD that changes
# its files, from the first commit on, with the state of the piece at the
# commit before as parent; the last state of each piece compares its MIDI
# files with the published ones.  CONFIG lists entries {"piece", "name",
# "before" or "at", "vars": {key: {file: [op, ...]}}}: variants of the
# state of the piece just before commit "before", or at its last state when
# "at" is "head", each with the ops of its key applied to each file, a
# path relative to the piece directory.  Patches are diffs of the piece
# from PATCHBASE, the base of the series (7970bea09).  A state of a commit
# whose piece directory has the same tree as a state of states18.json takes
# that state's engraving ("reuse"), which the remeasure run measured again,
# unless it is the last state of its piece and the round 18 state did not
# compare the MIDI files with the published ones; run.json lists only the
# other states.
import os
import sys
import json
import difflib
import subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import apply_ops

repo, base, head, config, out = sys.argv[1:6]
PATCHBASE = "7970bea09b9fcbadb571746b5c9e78a785264850"
here = os.path.dirname(os.path.abspath(__file__))
pieces = [l.strip() for l in open(os.path.join(here, "pieces.txt")) if l.strip()]


def git(*a):
    return subprocess.run(["git", "-C", repo, *a], check=True, capture_output=True, text=True).stdout


commits = git("rev-list", "--reverse", f"{base}..{head}").split()
index = [dict(n=n, sha=c, files=git("diff-tree", "--no-commit-id", "--name-only", "-r", c).split())
         for n, c in enumerate(commits, 1)]
for d in ("commits20", "variants20"):
    os.makedirs(os.path.join(out, d), exist_ok=True)
# Piece trees of the commit states of round 18
old = {}
for s18 in json.load(open(os.path.join(here, "states18.json"))):
    if s18["n"]:
        old.setdefault((s18["piece"], git("rev-parse", f"{s18['commit']}:ftp/{s18['piece']}").strip()), (s18["state"], s18["pub"]))
# Commit states of later rounds, given as ROUND=STATES.json in the REUSE
# environment variable, separated by commas, reused as ROUND/STATE
for item in filter(None, os.environ.get("REUSE", "").split(",")):
    tag, path = item.split("=", 1)
    for s2 in json.load(open(path)):
        if s2["n"] and not s2.get("reuse"):
            old.setdefault((s2["piece"], git("rev-parse", f"{s2['commit']}:ftp/{s2['piece']}").strip()), (f"{tag}/{s2['state']}", s2["pub"]))
states, bypiece = [], {}
for p in pieces:
    short = p.rsplit("/", 1)[1]
    mine = [e for e in index if e["n"] == 1 or any(f.startswith(f"ftp/{p}/") for f in e["files"])]
    prev = ""
    for e in mine:
        name = f"c{e['n']:02d}-{short}"
        d = git("diff", "--binary", PATCHBASE, e["sha"], "--", f"ftp/{p}")
        open(os.path.join(out, "commits20", f"{name}.diff"), "w").write(d)
        last = e is mine[-1]
        # A last state needs the comparison with the published MIDI files
        o = old.get((p, git("rev-parse", f"{e['sha']}:ftp/{p}").strip()))
        reuse = o[0] if o and (o[1] or not last) else ""
        states.append(dict(state=name, sha=PATCHBASE, piece=p, patch=f"commits20/{name}.diff" if d else "",
                           parent=prev, head=last, pub=last, commit=e["sha"], n=e["n"], reuse=reuse))
        prev = name
    bypiece[p] = [s for s in states if s["piece"] == p]
for e in json.load(open(config)):
    p, own = e["piece"], bypiece[e["piece"]]
    if e.get("at") == "head":
        par = own[-1]
    else:
        n = next(x["n"] for x in index if x["sha"].startswith(e["before"]))
        par = [s for s in own if s["n"] < n][-1]
    at = par["commit"]
    for k, files in e["vars"].items():
        paths = [f"ftp/{p}/{f}" for f in files]
        # Other files of the piece keep their state at the parent
        diff = git("diff", "--binary", PATCHBASE, at, "--", f"ftp/{p}", *(f":(exclude){f}" for f in paths))
        for f, ops in zip(paths, files.values()):
            old = git("show", f"{PATCHBASE}:{f}").splitlines(keepends=True)
            cur = git("show", f"{at}:{f}").splitlines(keepends=True)
            new = apply_ops(cur, [tuple(o) for o in ops], f)
            if new == cur:
                raise SystemExit(f"{f} {k}: no change")
            diff += "".join(difflib.unified_diff(old, new, f"a/{f}", f"b/{f}"))
        vname = f"{e['name']}-{k}"
        open(os.path.join(out, "variants20", f"{vname}.diff"), "w").write(diff)
        states.append(dict(state=vname, sha=PATCHBASE, piece=p, patch=f"variants20/{vname}.diff",
                           parent=par["state"], head=False, pub=False, commit=at, n=0, reuse=""))
json.dump(states, open(os.path.join(out, "states20.json"), "w"), indent=1)
run = [s for s in states if not s["reuse"]]
json.dump(run, open(os.path.join(out, "run.json"), "w"), indent=1)
print(len(run), "states to engrave,", len(states) - len(run), "reused")
json.dump(index, open(os.path.join(out, "commits20.json"), "w"), indent=1)
print(len(commits), "commits,", len(states), "states,", sum(1 for s in states if s["n"] == 0), "variants")
