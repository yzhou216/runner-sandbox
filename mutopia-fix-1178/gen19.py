# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: gen19.py REPO BASE HEAD CONFIG.json OUTDIR
#
# Writes OUTDIR/states19.json, OUTDIR/commits19/*.diff, and
# OUTDIR/variants19/*.diff for round 19 of the fix of #1178.  For each
# piece of pieces.txt, a state at each commit of BASE..HEAD that changes
# its files, from the first commit on, with the state of the piece at the
# commit before as parent; the last state of each piece compares its MIDI
# files with the published ones.  CONFIG lists entries {"piece", "name",
# "before" or "at", "vars": {key: {file: [op, ...]}}}: variants of the
# state of the piece just before commit "before", or at its last state when
# "at" is "head", each with the ops of its key applied to each file, a
# path relative to the piece directory.  Patches are diffs of the piece
# from PATCHBASE.  Only the variants and their parents are kept.
import os
import sys
import json
import difflib
import subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import apply_ops

repo, base, head, config, out = sys.argv[1:6]
PATCHBASE = "515a2f7a355b4951dea602e654bccf82e32a3d27"
here = os.path.dirname(os.path.abspath(__file__))
pieces = [l.strip() for l in open(os.path.join(here, "pieces.txt")) if l.strip()]


def git(*a):
    return subprocess.run(["git", "-C", repo, *a], check=True, capture_output=True, text=True).stdout


commits = git("rev-list", "--reverse", f"{base}..{head}").split()
index = [dict(n=n, sha=c, files=git("diff-tree", "--no-commit-id", "--name-only", "-r", c).split())
         for n, c in enumerate(commits, 1)]
for d in ("commits19", "variants19"):
    os.makedirs(os.path.join(out, d), exist_ok=True)
states, bypiece = [], {}
for p in pieces:
    short = p.rsplit("/", 1)[1]
    mine = [e for e in index if e["n"] == 1 or any(f.startswith(f"ftp/{p}/") for f in e["files"])]
    prev = ""
    for e in mine:
        name = f"c{e['n']:02d}-{short}"
        d = git("diff", "--binary", PATCHBASE, e["sha"], "--", f"ftp/{p}")
        open(os.path.join(out, "commits19", f"{name}.diff"), "w").write(d)
        last = e is mine[-1]
        states.append(dict(state=name, sha=PATCHBASE, piece=p, patch=f"commits19/{name}.diff" if d else "",
                           parent=prev, head=last, pub=last, commit=e["sha"], n=e["n"]))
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
        open(os.path.join(out, "variants19", f"{vname}.diff"), "w").write(diff)
        states.append(dict(state=vname, sha=PATCHBASE, piece=p, patch=f"variants19/{vname}.diff",
                           parent=par["state"], head=False, pub=False, commit=at, n=0))
# Only the variants and their parents run in round 19
keep = {s["parent"] for s in states if s["n"] == 0} | {s["state"] for s in states if s["n"] == 0}
states = [dict(s, parent="") if s["n"] else s for s in states if s["state"] in keep]
used = {os.path.basename(s["patch"]) for s in states if s["patch"].startswith("commits19/")}
for f in os.listdir(os.path.join(out, "commits19")):
    if f not in used:
        os.remove(os.path.join(out, "commits19", f))
json.dump(states, open(os.path.join(out, "states19.json"), "w"), indent=1)
json.dump(index, open(os.path.join(out, "commits19.json"), "w"), indent=1)
print(len(commits), "commits,", len(states), "states,", sum(1 for s in states if s["n"] == 0), "variants")
