# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Helpers of gen.py: edits of the files of a piece at a commit, written as
# unified diffs.
import re
import subprocess
import difflib


def git(repo, *a):
    return subprocess.run(["git", "-C", repo, *a], check=True, capture_output=True, text=True).stdout


def short(p):
    return re.sub(r"^.*/", "", p)


def apply_ops(lines, ops, path):
    """Apply edit operations to a list of lines (with newlines)."""
    out = list(lines)
    drop = set()
    for op in ops:
        kind = op[0]
        if kind == "dl":
            hits = [i for i, l in enumerate(out) if re.search(op[1], l)]
            if not hits:
                raise SystemExit(f"{path}: no line matches {op[1]!r}")
            drop.update(hits)
        elif kind == "dln":
            n, expect = op[1], op[2]
            if not re.search(expect, out[n - 1]):
                raise SystemExit(f"{path}:{n}: {out[n - 1]!r} does not match {expect!r}")
            drop.add(n - 1)
        elif kind == "sub":
            n, old, new = op[1], op[2], op[3]
            if old not in out[n - 1]:
                raise SystemExit(f"{path}:{n}: {old!r} not in {out[n - 1]!r}")
            out[n - 1] = out[n - 1].replace(old, new, op[4] if len(op) > 4 else -1)
        elif kind == "suball":
            c = 0
            for i, l in enumerate(out):
                nl = re.sub(op[1], op[2], l)
                if nl != l:
                    out[i] = nl
                    c += 1
            if not c:
                raise SystemExit(f"{path}: no line matches {op[1]!r}")
        elif kind in ("blk", "blkb"):
            i = 0
            hit = False
            while i < len(out):
                if re.search(op[1], out[i]):
                    j = i
                    while not re.search(op[2], out[j]):
                        j += 1
                    while kind == "blkb" and j + 1 < len(out) and not out[j + 1].strip():
                        j += 1
                    drop.update(range(i, j + 1))
                    hit = True
                    i = j + 1
                else:
                    i += 1
            if not hit:
                raise SystemExit(f"{path}: no block {op[1]!r}")
        elif kind == "dlvar":
            # Delete the lines that match op[2] in the definition of the
            # variable op[1], from its "name =" line to the next top-level
            # definition; op[3], if given, lists which matches (0-based)
            var, rx = op[1], op[2]
            starts = [i for i, l in enumerate(out) if re.match(rf"^{var}\s*=", l)]
            if len(starts) != 1:
                raise SystemExit(f"{path}: {len(starts)} definitions of {var}")
            s = starts[0]
            e = next((i for i in range(s + 1, len(out)) if re.match(r"^[A-Za-z\\]", out[i])), len(out))
            hits = [i for i in range(s, e) if re.search(rx, out[i])]
            if len(op) > 3:
                hits = [hits[k] for k in op[3]]
            if not hits:
                raise SystemExit(f"{path}: no line of {var} matches {rx!r}")
            drop.update(hits)
        else:
            raise SystemExit(f"unknown op {kind}")
    return [l for i, l in enumerate(out) if i not in drop]


def patch(repo, sha, piece, edits):
    """Unified diff of the edits [(file under the piece, ops)] at sha."""
    diff = []
    for f, ops in edits:
        path = f"ftp/{piece}/{f}"
        old = git(repo, "show", f"{sha}:{path}").splitlines(keepends=True)
        new = apply_ops(old, ops, path)
        if new == old:
            raise SystemExit(f"{path}: no change")
        diff += difflib.unified_diff(old, new, f"a/{path}", f"b/{path}")
    return "".join(diff)
