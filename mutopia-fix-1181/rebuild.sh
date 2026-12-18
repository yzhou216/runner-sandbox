#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Rebuilds fix-final in the order feeb12846, avoid-slur, padding, y10,
# fixed-alignment-extra-space, update, rest, so that no commit edits a
# line that a later one removes.  The tree before the update must equal
# that of the old order's aca051753.
set -euo pipefail
SP=/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-0afcf684-2d3dccdd15d878cf/ee4317ed-3708-4a5d-bd81-635b125af425/scratchpad
PY=/nix/store/phzh0ymkfypfmmcgcdmj6rhd73iypiax-python3-3.14.10/bin/python3
P=ftp/ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-lys
OLDTIP=$1 OLDY10=$2 OLDUPDATE=$3
pick() { git -c rerere.enabled=false cherry-pick "$@" >/dev/null; }
git switch --quiet --force-create fix-final feeb12846
pick f26923c15
git commit --quiet --amend --cleanup=strip -F "$SP/msg/slur.txt"
pick e37ae7c55
git commit --quiet --amend --cleanup=strip -F "$SP/msg/pad.txt"
"$PY" -I - "$P" <<'PYEOF'
import sys
p = sys.argv[1]
for name, fae, y in (("a4-chopin-25-02-wfp.ly", "-6", "97.4"), ("letter-chopin-25-02-wfp.ly", "-8", "95.1")):
    path = f"{p}/{name}"
    text = open(path, encoding="utf-8").read()
    old = ("    \\overrideProperty #\"Score.NonMusicalPaperColumn\" #'line-break-system-details\n"
           f"    #'((fixed-alignment-extra-space . {fae}) (Y-offset . {y})) % mit Zeilen-Korrektur\n")
    if text.count(old) != 1:
        sys.exit(f"{path}: {text.count(old)} matches")
    open(path, "w", encoding="utf-8").write(text.replace(old, ""))
PYEOF
git add -- "$P"
git commit --quiet --cleanup=strip --date="$(git log -1 --format=%aI "$OLDY10")" -F "$SP/msg/y10.txt"
# Bar 10 lines are gone here; resolve their hunks to this side
pick -X ours 1101a703c
git commit --quiet --amend --cleanup=strip -F "$SP/msg/fae.txt"
git diff --quiet "$OLDY10" HEAD || { echo "tree before update differs from $OLDY10"; exit 1; }
pick "$OLDY10".."$OLDTIP"
git diff --quiet "$OLDTIP" HEAD || { echo "final tree differs from $OLDTIP"; exit 1; }
git log --oneline 37e804ce2..HEAD | wc -l
