# Usage: build.py REPO STEPS.json [START]
#
# Makes one commit per step on the current branch of REPO.  A step is
# {"pick": SHA, "msg": FILE} to cherry-pick a commit with a new message,
# or {"edits": [[PATH, OPS], ...], "msg": FILE} to edit files with the ops
# of lib.apply_ops and commit them.
import json
import os
import sys
import subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import apply_ops

repo, steps = sys.argv[1], json.load(open(sys.argv[2]))
start = int(sys.argv[3]) if len(sys.argv) > 3 else 0


def git(*a):
    r = subprocess.run(["git", "-C", repo, *a], capture_output=True, text=True)
    if r.returncode:
        raise SystemExit(f"git {' '.join(a)}: {r.returncode}\n{r.stdout}\n{r.stderr}")
    return r.stdout


for st in steps[start:]:
    if "pick" in st:
        git("cherry-pick", "--no-commit", st["pick"])
    else:
        for path, ops in st["edits"]:
            full = os.path.join(repo, path)
            old = open(full, encoding="utf-8").read().splitlines(keepends=True)
            new = apply_ops(old, [tuple(o) for o in ops], path)
            if new == old:
                raise SystemExit(f"{path}: no change")
            open(full, "w", encoding="utf-8").write("".join(new))
            git("add", "--", path)
    git("commit", "--quiet", "--file", st["msg"])
    print(git("log", "-1", "--format=%h %s").strip())
