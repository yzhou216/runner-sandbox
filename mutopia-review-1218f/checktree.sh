#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: checktree.sh SCRIPT SHARD OUT
#
# Runs the engraving script SCRIPT of the head, cut off right after its
# check of the mutopiacomposer keys, on every piece of shard SHARD (K/N)
# of the checkout in the current directory, in the shell of its nix
# develop, so that each piece is converted with convert-ly as in the build
# and the check reads the same files.  Writes the log of each piece and a
# summary into OUT.
set -o errexit -o nounset -o pipefail
script=$1
shard=$2
out=$3
mkdir -p -- "$out/logs"
git log -1 --format='checkout %H %T %s' | tee "$out/tree.txt"
sha256sum -- "$script" build-aux/engrave-piece.sh build-aux/piece-files.sh | tee --append "$out/tree.txt"
# Copy of the script that stops after the check, before LilyPond runs
awk '/^# Options that include the catalog of composers/ && !done {
       print "printf \"check-only status=%s\\n\" \"$status\" >>\"$log\""
       print "exit 0"
       done = 1
     }
     { print }
     END { if (!done) exit 1 }' "$script" >build-aux/engrave-check.sh
chmod +x build-aux/engrave-check.sh
diff -u "$script" build-aux/engrave-check.sh | tee "$out/engrave-check.diff" || true
# shellcheck disable=SC2016
SHARD=$shard OUT=$out nix develop --command bash -c '
  set -o errexit -o nounset -o pipefail
  export LILYPOND_VERSION=$(lilypond --version | sed --quiet --regexp-extended "1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p")
  export LILYPOND_HASH=none
  printf "LilyPond %s\n" "$LILYPOND_VERSION" | tee --append "$OUT/tree.txt"
  build-aux/list-pieces.sh "$RUNNER_TEMP/stamps" "$SHARD" >"$OUT/pieces.txt"
  wc -l <"$OUT/pieces.txt"
  xargs --arg-file="$OUT/pieces.txt" --max-procs="$(nproc)" -I{} bash -c '\''
    p=$1
    build-aux/engrave-check.sh "$p" "$RUNNER_TEMP/dist/$p" "$RUNNER_TEMP/meta/$p.scm" "$OUT/logs/$p.log" "$RUNNER_TEMP/ly/$p" ||
      printf "script-exit %s %s\n" "$?" "$p" >>"$OUT/exits.txt"
  '\'' _ {}
'
{
  printf 'pieces %s\n' "$(wc -l <"$out/pieces.txt")"
  printf 'logs %s\n' "$(find "$out/logs" -name '*.log' | wc -l)"
  printf 'check-only lines %s\n' "$(grep -rh '^check-only status=' "$out/logs" | wc -l)"
  grep -rh '^check-only status=' "$out/logs" | sort | uniq -c
  printf '== unknown keys\n'
  grep -r 'has no such key' "$out/logs" | sed "s|^$out/logs/||" || true
  printf '== failed before the check\n'
  grep -rl '^check-only status=failed' "$out/logs" | sed "s|^$out/logs/||" | while IFS= read -r f; do
    printf '%s: %s\n' "$f" "$(grep -v '^check-only' "$out/logs/$f" | head -n 3 | tr '\n' ' ')"
  done
  printf '== script exits\n'
  cat "$out/exits.txt" 2>/dev/null || true
} | tee "$out/summary.txt"
