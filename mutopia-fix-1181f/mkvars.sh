#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Usage: mkvars.sh HEAD
# Writes the variants of the sandbox branch mutopia/2026-12-19-fix-1181f
# from the rebuilt head HEAD of treewide/syntax: n-head, its 46 pieces;
# n-ka, n-kpp, n-kf, n-kfae, and n-y39, its PS-chopin-25-02 with one change
# undone; and n-ss, its chopin-op-10-09-wfi with the global staff size.
set -euo pipefail
SP=/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-5265b08a-71959e29b352321a/1df4b100-f85b-46aa-a842-b819c0607abb/scratchpad
WT=/home/yiyu/.t3/worktrees/MutopiaProject/t3-5265b08a-71959e29b352321a
SB=$SP/sb
V=$SB/mutopia-fix-1181f/variants
PS=ChopinFF/O25/PS-chopin-25-02
P=ftp/$PS/PS-chopin-25-02-lys
W09=ChopinFF/O10/chopin-op-10-09-wfi
head=${1:?head}
PY="nix shell nixpkgs#python3 --command python3 -I"

# Variant $1 with the PS-chopin-25-02 files of HEAD
ps() {
  local d=$V/$1/$P f
  rm -rf -- "${V:?}/${1:?}"
  mkdir -p -- "$d"
  for f in a4-chopin-25-02-wfp a4-PS-chopin-25-02-i letter-chopin-25-02-wfp letter-PS-chopin-25-02-i; do
    git -C "$WT" show "$head:$P/$f.ly" >"$d/$f.ly"
  done
  printf '%s\n' "$PS" >"$V/$1/pieces.txt"
}

# Replace OLD by NEW exactly once in each file
edit() {
  $PY -c '
import sys
old, new = sys.argv[1].encode().decode("unicode_escape"), sys.argv[2].encode().decode("unicode_escape")
for path in sys.argv[3:]:
    t = open(path, encoding="utf-8").read()
    if t.count(old) != 1:
        sys.exit(f"{path}: {t.count(old)} matches")
    open(path, "w", encoding="utf-8").write(t.replace(old, new))
' "$@"
}

ps n-head
git -C "$SB" show rev:mutopia-review-1181f/variants/head/pieces.txt >"$V/n-head/pieces.txt"

ps n-ka
edit '        -2%F\n        >\n        \\arpeggio\n        ~\n' '        -2%F\n        >\n        ~\n' \
  "$V/n-ka/$P/a4-PS-chopin-25-02-i.ly" "$V/n-ka/$P/letter-PS-chopin-25-02-i.ly"

ps n-kpp
edit '    % Without this override, the pp touches the arpeggio.\n    \\once\\override DynamicText.self-alignment-X = #LEFT % no-midi\n' '' \
  "$V/n-kpp/$P"/*.ly

ps n-kf
edit "        \\\\set fingeringOrientations = #'(left)\n        <f'%N\n" "        \\\\set fingeringOrientations = #'(left)\n        #(Finger -1 .2 #t)\n        <f'%N\n" \
  "$V/n-kf/$P/a4-PS-chopin-25-02-i.ly" "$V/n-kf/$P/letter-PS-chopin-25-02-i.ly"

ps n-y39
edit "    s s s \\\\!      s^\\\\> s s    s s s       s s s \\\\!          % Takt 38\n" \
  "    s s s \\\\!      s^\\\\> s s    s s s       s s s \\\\!          % Takt 38\n    \\\\overrideProperty Score.NonMusicalPaperColumn.line-break-system-details\n    #'((fixed-alignment-extra-space . -8) (Y-offset . 89)) % mit Zeilen-Korrektur\n" \
  "$V/n-y39/$P/letter-PS-chopin-25-02-i.ly"

# Variant e-kfae of run 50458009352 with #(Finger -1 0 #t) of the head
ps n-kfae
for f in a4-chopin-25-02-wfp a4-PS-chopin-25-02-i letter-chopin-25-02-wfp letter-PS-chopin-25-02-i; do
  git -C "$SB" show "fix:mutopia-fix-1181/variants/e-kfae/$P/$f.ly" >"$V/n-kfae/$P/$f.ly"
done
edit "        \\\\set fingeringOrientations = #'(left)\n        <f,%N\n" "        \\\\set fingeringOrientations = #'(left)\n        #(Finger -1 0 #t)\n        <f,%N\n" \
  "$V/n-kfae/$P/a4-PS-chopin-25-02-i.ly" "$V/n-kfae/$P/letter-PS-chopin-25-02-i.ly"

rm -rf -- "${V:?}/n-ss"
mkdir -p -- "$V/n-ss/ftp/$W09"
git -C "$WT" show "$head:ftp/$W09/chopin-op-10-09-wfi.ly" >"$V/n-ss/ftp/$W09/chopin-op-10-09-wfi.ly"
edit '\\include "deutsch.ly"\n\nglobal =' '\\include "deutsch.ly"\n\n#(set-global-staff-size 19)\n\nglobal =' \
  "$V/n-ss/ftp/$W09/chopin-op-10-09-wfi.ly"
printf '%s\n' "$W09" >"$V/n-ss/pieces.txt"
echo done
