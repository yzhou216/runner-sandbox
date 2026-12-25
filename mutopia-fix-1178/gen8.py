# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: gen8.py REPO CONFIG.json OUTDIR
#
# Writes OUTDIR/states8.json, OUTDIR/commits8/*.diff, and
# OUTDIR/variants8/*.diff for round 8 of the fix of #1178.  CONFIG lists
# entries {"piece", "at", "name", "file", "vars": {key: [op, ...]}}: the
# state of the piece at commit "at", named "name", and each variant of it
# with the ops of its key applied to "file", a path relative to the piece
# directory.  Patches are diffs of the piece from PATCHBASE.
import os
import sys
import json
import difflib
import subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import apply_ops

repo, config, out = sys.argv[1:4]
PATCHBASE = "515a2f7a355b4951dea602e654bccf82e32a3d27"


def git(*a):
    return subprocess.run(["git", "-C", repo, *a], check=True, capture_output=True, text=True).stdout


for d in ("commits8", "variants8"):
    os.makedirs(os.path.join(out, d), exist_ok=True)
states = []
for e in json.load(open(config)):
    p, at, name = e["piece"], git("rev-parse", e["at"]).strip(), e["name"]
    d = git("diff", "--binary", PATCHBASE, at, "--", f"ftp/{p}")
    open(os.path.join(out, "commits8", f"{name}.diff"), "w").write(d)
    states.append(dict(state=name, sha=PATCHBASE, piece=p, patch=f"commits8/{name}.diff" if d else "",
                       parent="", head=False, pub=e.get("pub", False), commit=at, n=0))
    for k, ops in e.get("vars", {}).items():
        f = f"ftp/{p}/{e['file']}"
        old = git("show", f"{PATCHBASE}:{f}").splitlines(keepends=True)
        cur = git("show", f"{at}:{f}").splitlines(keepends=True)
        new = apply_ops(cur, [tuple(o) for o in ops], f)
        if new == cur:
            raise SystemExit(f"{f} {k}: no change")
        # Other files of the piece keep their state at "at"
        rest = git("diff", "--binary", PATCHBASE, at, "--", f"ftp/{p}", f":(exclude){f}")
        vname = f"{name}-{k}"
        open(os.path.join(out, "variants8", f"{vname}.diff"), "w").write(
            rest + "".join(difflib.unified_diff(old, new, f"a/{f}", f"b/{f}")))
        states.append(dict(state=vname, sha=PATCHBASE, piece=p, patch=f"variants8/{vname}.diff",
                           parent=name, head=False, pub=False, commit=at, n=0))
json.dump(states, open(os.path.join(out, "states8.json"), "w"), indent=1)
print(len(states), "states,", sum(1 for s in states if s["parent"]), "variants")
