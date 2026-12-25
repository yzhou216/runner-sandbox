# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: gen9.py REPO BASE HEAD OUTDIR PIECE...
#
# Writes OUTDIR/states9.json, OUTDIR/commits9/*.diff, and
# OUTDIR/commits9.json for round 9 of the fix of #1178: each PIECE, a path
# below ftp/, at the first commit of BASE..HEAD and at each commit that
# changes it.  Patches are diffs of the piece from PATCHBASE.
import os
import sys
import json
import subprocess

repo, base, head, out = sys.argv[1:5]
PIECES = sys.argv[5:]
PATCHBASE = "515a2f7a355b4951dea602e654bccf82e32a3d27"


def git(*a):
    return subprocess.run(["git", "-C", repo, *a], check=True, capture_output=True, text=True).stdout


commits = git("rev-list", "--reverse", f"{base}..{head}").split()
index = [dict(n=n, sha=c, subject=git("log", "-1", "--format=%s", c).strip(),
              files=git("diff-tree", "--no-commit-id", "--name-only", "-r", c).split())
         for n, c in enumerate(commits, 1)]
os.makedirs(os.path.join(out, "commits9"), exist_ok=True)
states = []
for p in PIECES:
    short = p.rsplit("/", 1)[1]
    prev = ""
    mine = [e for e in index if e["n"] == 1 or any(f.startswith(f"ftp/{p}/") for f in e["files"])]
    for e in mine:
        name = f"c{e['n']:02d}-{short}"
        d = git("diff", "--binary", PATCHBASE, e["sha"], "--", f"ftp/{p}")
        open(os.path.join(out, "commits9", f"{name}.diff"), "w").write(d)
        states.append(dict(state=name, sha=PATCHBASE, piece=p, patch=f"commits9/{name}.diff" if d else "",
                           parent=prev, head=e is mine[-1], pub=e is mine[-1], commit=e["sha"], n=e["n"]))
        prev = name
json.dump(states, open(os.path.join(out, "states9.json"), "w"), indent=1)
json.dump(index, open(os.path.join(out, "commits9.json"), "w"), indent=1)
print(len(commits), "commits,", len(states), "states")
