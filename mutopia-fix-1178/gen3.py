# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: gen3.py REPO BASE HEAD OUTDIR [PATCHBASE]
#
# Writes OUTDIR/states3.json and OUTDIR/commits/*.diff to verify the
# commits BASE..HEAD of the fixed branch: for each of the 46 pieces, a
# state at each commit that changes its files, from the first commit of
# the branch on, as the diff of the piece from PATCHBASE (da3996558 by
# default) to the commit, with the state of the piece at the commit
# before it as parent.  The last state of each piece compares its MIDI
# files with the published ones.
import os
import sys
import json
import subprocess

repo, base, head, out = sys.argv[1:5]
DA = sys.argv[5] if len(sys.argv) > 5 else "da3996558abee617f55b168df75504ed74edcdce"
here = os.path.dirname(os.path.abspath(__file__))
pieces = [l.strip() for l in open(os.path.join(here, "pieces.txt")) if l.strip()]


def git(*a):
    return subprocess.run(["git", "-C", repo, *a], check=True, capture_output=True, text=True).stdout


commits = git("rev-list", "--reverse", f"{base}..{head}").split()
os.makedirs(os.path.join(out, "commits"), exist_ok=True)
states, index = [], []
for n, c in enumerate(commits, 1):
    files = git("diff-tree", "--no-commit-id", "--name-only", "-r", c).split()
    index.append(dict(n=n, sha=c, subject=git("log", "-1", "--format=%s", c).strip(), files=files))
last = {}
for p in pieces:
    short = p.rsplit("/", 1)[1]
    prev = ""
    for e in index:
        if e["n"] > 1 and not any(f.startswith(f"ftp/{p}/") for f in e["files"]):
            continue
        name = f"c{e['n']:02d}-{short}"
        d = git("diff", "--binary", DA, e["sha"], "--", f"ftp/{p}")
        path = f"commits/{name}.diff"
        open(os.path.join(out, path), "w").write(d)
        states.append(dict(state=name, sha=DA, piece=p, patch=path if d else "", parent=prev, head=False, pub=False,
                           commit=e["sha"], n=e["n"]))
        prev = name
    last[p] = prev
for s in states:
    if last[s["piece"]] == s["state"]:
        s["pub"] = True
        s["head"] = True
json.dump(states, open(os.path.join(out, "states3.json"), "w"), indent=1)
json.dump(index, open(os.path.join(out, "commits.json"), "w"), indent=1)
print(len(commits), "commits,", len(states), "states")
