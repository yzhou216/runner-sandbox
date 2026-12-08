#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Compare the outputs of GHC 6.2.2's stage1 compiler, base and haskell98 that
# build.sh packed for the OLD and NEW commits.  Store paths differ between the
# two builds because their inputs do, so every /nix/store/<32 chars>- in a copy
# of each tree becomes /nix/store/eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee-; the hash
# alphabet has no e, o, t or u, so only real hashes match and the length stays
# the same.  Then compare the file lists and every file, and describe what
# differs in the ones that do.
#   bash compare.sh
set -uo pipefail
here=$(dirname "$(realpath "$0")")
out=$here/out
work=${RUNNER_TEMP:-/tmp}/compare
reports=$here/report
report=$reports/report.txt
rm -rf "$work" "$reports"
mkdir -p "$work/old" "$work/new" "$out" "$reports"
: > "$report"

say() { printf '%s\n' "$*" | tee -a "$report"; }

for v in old new; do
  for a in "$out/$v"-*.tar.gz; do
    [ -f "$a" ] || continue
    tar -xzf "$a" -C "$work/$v" || {
      say "cannot unpack $a"
      exit 1
    }
  done
  find "$work/$v/nix/store" -maxdepth 1 -mindepth 1 > /dev/null 2>&1 || {
    say "nothing unpacked for $v"
    exit 1
  }
done
chmod -R u+w "$work"

hash='s{/nix/store/[0-9a-df-np-sv-z]{32}-}{/nix/store/eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee-}g'

# File types, names and symlink targets, with hashes normalised in targets
list_tree() {
  (cd "$1" && find . -mindepth 1 -printf '%y %P %l\n' | LC_ALL=C sort) |
    perl -pe "$hash"
}

compare_ar() {
  local o=$1 n=$2 a b members same=0 diff=0 m
  a=$(mktemp -d) b=$(mktemp -d)
  (cd "$a" && ar x "$o" 2> /dev/null) || { say "  ar cannot extract $o"; return; }
  (cd "$b" && ar x "$n" 2> /dev/null) || { say "  ar cannot extract $n"; return; }
  members=$(cd "$a" && find . -type f | wc -l)
  while IFS= read -r m; do
    if [ -f "$b/$m" ] && cmp -s "$a/$m" "$b/$m"; then
      same=$((same + 1))
    else
      diff=$((diff + 1))
      say "  archive member $m differs: $(cmp -l "$a/$m" "$b/$m" 2> /dev/null | wc -l) bytes"
    fi
  done < <(cd "$a" && find . -type f | LC_ALL=C sort)
  say "  archive: $members members, identical $same, differing $diff"
  rm -rf "$a" "$b"
}

describe() {
  local pkg=$1 f=$2 od=$3 nd=$4
  say "--- $f: $(stat -c%s "$od/$f") to $(stat -c%s "$nd/$f") bytes," \
    "$(cmp -l "$od/$f" "$nd/$f" 2> /dev/null | wc -l) bytes differ"
  say "  first: $(cmp -l "$od/$f" "$nd/$f" 2> /dev/null | head -5 | tr '\n' ' ')"
  case $f in
    *.a)
      compare_ar "$od/$f" "$nd/$f"
      ;;
  esac
  case $(head -c 4 "$od/$f" | od -An -tx1 | tr -d ' \n') in
    7f454c46)
      say "  ELF, objdump -d difference:"
      diff <(objdump -d "$od/$f") <(objdump -d "$nd/$f") 2>&1 |
        head -20 | sed 's/^/    /' | tee -a "$report"
      say "  strings difference:"
      diff <(strings "$od/$f") <(strings "$nd/$f") 2>&1 |
        head -10 | sed 's/^/    /' | tee -a "$report"
      ;;
    *)
      case $f in
        *.hi)
          say "  .hi strings difference:"
          diff <(strings "$od/$f") <(strings "$nd/$f") 2>&1 |
            head -10 | sed 's/^/    /' | tee -a "$report"
          ;;
      esac
      ;;
  esac
}

status=0
for pkg in base haskell98 stage1; do
  say ""
  say "=== $pkg"
  od=$(find "$work/old/nix/store" -maxdepth 1 -type d \
    -name "*-ghc-6.2.2-$pkg-6.2.2")
  nd=$(find "$work/new/nix/store" -maxdepth 1 -type d \
    -name "*-ghc-6.2.2-$pkg-6.2.2")
  if [ -z "$od" ] || [ -z "$nd" ]; then
    say "missing output: old '${od}' new '${nd}'"
    status=1
    continue
  fi
  say "old ${od#"$work/old"}"
  say "new ${nd#"$work/new"}"

  while IFS= read -r -d '' f; do
    grep -qa '/nix/store/' "$f" && perl -0777 -pi -e "$hash" "$f"
  done < <(find "$od" -type f -print0)
  while IFS= read -r -d '' f; do
    grep -qa '/nix/store/' "$f" && perl -0777 -pi -e "$hash" "$f"
  done < <(find "$nd" -type f -print0)

  diff -u <(list_tree "$od") <(list_tree "$nd") > "$reports/$pkg.list.diff"
  if [ -s "$reports/$pkg.list.diff" ]; then
    say "file lists differ:"
    head -40 "$reports/$pkg.list.diff" | tee -a "$report"
    status=1
  else
    say "file lists identical, $(list_tree "$od" | wc -l) entries"
  fi

  mapfile -t files < <(cd "$od" && find . -type f -printf '%P\n' | LC_ALL=C sort)
  same=0
  differing=()
  for f in "${files[@]}"; do
    if [ -f "$nd/$f" ] && cmp -s "$od/$f" "$nd/$f"; then
      same=$((same + 1))
    else
      differing+=("$f")
    fi
  done
  say "files: ${#files[@]} here, $same identical, ${#differing[@]} differing"
  if [ "${#differing[@]}" -gt 0 ]; then
    status=1
    printf '%s\n' "${differing[@]}" > "$reports/$pkg.differing.txt"
    for f in "${differing[@]}"; do
      [ -f "$nd/$f" ] || { say "--- $f: missing on the new side"; continue; }
      describe "$pkg" "$f" "$od" "$nd"
    done
  fi
done

say ""
if [ "$status" -eq 0 ]; then
  say "RESULT: stage1, base and haskell98 are identical after normalising store hashes"
else
  say "RESULT: at least one of stage1, base and haskell98 differs; see above"
fi
exit "$status"
