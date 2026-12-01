#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Evaluates the outputs of github.com/yzhou216/flake listed in
# flake-check/targets at the commit in flake-check/base, and again with
# flake-check/flake.patch applied, then reports which derivations,
# evaluation warnings, and lint findings differ between the two.
#
# Usage: run.sh [linux|darwin]
set -euo pipefail

mode=${1:-linux}
here=$(cd "$(dirname "$0")" && pwd)
out=${RESULTS:-$PWD/results}
work=${WORK:-$(mktemp -d)}
url=${FLAKE_URL:-https://gitlab.com/yiyuz/flake.git}
base=$(grep -v '^#' "$here/base" | tr -d '[:space:]')
mkdir -p "$out"

git config --global user.name flake-check
git config --global user.email flake-check@localhost
git config --global advice.detachedHead false

git clone --quiet "$url" "$work/base"
git -C "$work/base" checkout --quiet -b flake-check "$base"

# flake-check/base.patch, if present, goes into both trees first, for
# changes that are not in the repository yet
if [ -s "$here/base.patch" ] && grep -q '^diff --git ' "$here/base.patch"; then
  git -C "$work/base" apply --index --whitespace=nowarn "$here/base.patch"
  git -C "$work/base" commit --quiet -m "flake-check: base.patch"
fi

# SERIES_INDEX=k compares commit k of flake-check/series with the commits
# before it, which both trees get
patch_file=$here/flake.patch
series_note=
if [ -n "${SERIES_INDEX:-}" ]; then
  series=()
  while IFS= read -r f; do series+=("$f"); done < <(ls "$here"/series/*.patch | sort)
  k=$SERIES_INDEX
  for ((i = 0; i < k - 1; i++)); do
    git -C "$work/base" am --quiet "${series[$i]}"
  done
  patch_file=${series[$((k - 1))]}
  series_note="Commit $k of ${#series[@]}: $(grep -m 1 '^Subject:' "$patch_file" | sed -E 's/^Subject: (\[PATCH[^]]*\] )?//'); the base has the commits before it."
fi
git clone --quiet --branch flake-check "$work/base" "$work/cand"

patched=no
if [ -s "$patch_file" ] && grep -q '^diff --git ' "$patch_file"; then
  git -C "$work/cand" apply --index --whitespace=nowarn "$patch_file"
  git -C "$work/cand" commit --quiet -m candidate
  patched=yes
fi

# Lock inputs that the candidate adds, without updating the others
lock_note=
if [ "$patched" = yes ] && [ "$mode" = linux ]; then
  if (cd "$work/cand" && nix flake lock 2>"$out/lock.err"); then
    if ! git -C "$work/cand" diff --quiet -- flake.lock; then
      cp "$work/cand/flake.lock" "$out/flake.lock.new"
      git -C "$work/cand" commit --quiet -am "candidate: lock"
      lock_note="nix flake lock changed flake.lock; the new file is flake.lock.new in the results artifact."
    else
      lock_note="nix flake lock left flake.lock unchanged."
    fi
  else
    lock_note="nix flake lock failed: $(tail -n 5 "$out/lock.err")"
  fi
fi

targets=()
while read -r t; do
  t=${t%%#*}
  t=$(echo "$t" | xargs)
  [ -z "$t" ] && continue
  case "$mode:$t" in
    darwin:darwinConfigurations.*) targets+=("$t") ;;
    linux:darwinConfigurations.*) ;;
    darwin:*) ;;
    *) targets+=("$t") ;;
  esac
done <"$here/targets"

evaluate() { # tree
  local tree=$1 t f
  local impure=(--impure)
  # PURE evaluates the candidate without --impure, to show that it can be
  if [ "$tree" = cand ] && [ -n "${PURE:-}" ]; then impure=(); fi
  mkdir -p "$out/$tree"
  for t in "${targets[@]}"; do
    f="$out/$tree/$t"
    # Guarded, since the Bash 3.2 of macOS rejects an empty array under set -u
    if nix eval ${impure[@]+"${impure[@]}"} --raw "$work/$tree#$t.drvPath" >"$f.drv" 2>"$f.err"; then
      :
    else
      echo ERROR >"$f.drv"
    fi
  done
}

# Evaluate both trees at once; each fetches the same inputs
evaluate base &
pid=$!
evaluate cand
wait "$pid"

# Values of flake-check/values, a line `<attribute>` or
# `<attribute> | <function>`, for each tree in one `nix eval --json` of
# an attribute set, so that each configuration is evaluated once.  An
# attribute that a tree lacks evaluates to "<missing>".
values=()
if [ -f "$here/values" ]; then
  while IFS= read -r v; do
    v=${v%%#*}
    v=$(echo "$v" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
    [ -z "$v" ] && continue
    case "$mode:$v" in
      darwin:darwinConfigurations.*) values+=("$v") ;;
      linux:darwinConfigurations.*) ;;
      darwin:*) ;;
      *) values+=("$v") ;;
    esac
  done <"$here/values"
fi
value_name() { # line
  echo "${1%% | *}"
}
evaluate_values() { # tree
  local tree=$1 v attr fn expr
  expr="let f = builtins.getFlake \"$work/$tree\"; in {"
  for v in "${values[@]}"; do
    attr=$(value_name "$v")
    case $v in
      *" | "*) fn=${v#* | } ;;
      *) fn="x: x" ;;
    esac
    expr="$expr \"$attr\" = if f ? $attr then ($fn) f.$attr else \"<missing>\";"
  done
  expr="$expr }"
  echo "$expr" >"$out/values-$tree.nix"
  if ! nix eval --impure --json --expr "$expr" >"$out/values-$tree.json" 2>"$out/values-$tree.err"; then
    echo '{}' >"$out/values-$tree.json"
  fi
}
if [ "${#values[@]}" -gt 0 ]; then
  evaluate_values base &
  pid=$!
  evaluate_values cand
  wait "$pid"
fi

# On GNU/Linux, build the treefmt check of the candidate if it has one,
# and run `nix fmt` twice on a copy of it: the first diff is what the
# formatters change, and the second must be empty
fmt_note=
if [ "$mode" = linux ]; then
  if nix eval --raw "$work/cand#checks.x86_64-linux.treefmt.drvPath" >"$out/treefmt-check.drv" 2>"$out/treefmt-check.err"; then
    if nix build --no-link -L "$work/cand#checks.x86_64-linux.treefmt" >"$out/treefmt-check.log" 2>&1; then
      fmt_note="The treefmt check passed."
    else
      fmt_note="The treefmt check **failed**."
    fi
  else
    fmt_note="The candidate has no treefmt check."
  fi
  if nix eval --raw "$work/cand#formatter.x86_64-linux.drvPath" >/dev/null 2>&1; then
    git clone --quiet "$work/cand" "$work/fmt"
    for n in 1 2; do
      if ! (cd "$work/fmt" && nix fmt -- --no-cache) >"$out/fmt$n.log" 2>&1; then
        fmt_note="$fmt_note \`nix fmt\` run $n **failed**."
      fi
      git -C "$work/fmt" diff >"$out/fmt$n.diff"
      git -C "$work/fmt" commit --quiet -am "nix fmt $n" || true
    done
    fmt_note="$fmt_note \`nix fmt\` changes $(grep -c '^diff --git' "$out/fmt1.diff" || true) files on its first run and $(grep -c '^diff --git' "$out/fmt2.diff" || true) on its second."
  fi
  # `nix flake check` of the candidate, for the series indexes that
  # flake-check/flake-check-at lists, and for a line `patch` there in a
  # run of flake.patch
  if [ -f "$here/flake-check-at" ] && grep -qx "${SERIES_INDEX:-patch}" "$here/flake-check-at"; then
    if (cd "$work/cand" && nix flake check --impure --all-systems --keep-going) >"$out/flake-check.log" 2>&1; then
      fmt_note="$fmt_note \`nix flake check --impure --all-systems --keep-going\` passed."
    else
      fmt_note="$fmt_note \`nix flake check --impure --all-systems --keep-going\` **failed**; see flake-check.log."
    fi
  fi
fi

r=$out/results.md
{
  echo "## flake-check ($mode)"
  echo
  echo "Base \`$base\`; candidate: $( [ "$patched" = yes ] && git -C "$work/cand" diff --shortstat origin/flake-check HEAD || echo 'no patch, same as base')"
  echo
  [ -n "$lock_note" ] && { echo "$lock_note"; echo; }
  [ -n "$series_note" ] && { echo "$series_note"; echo; }
  [ -n "${PURE:-}" ] && { echo "The candidate is evaluated without --impure, the base with it."; echo; }
  [ -n "$fmt_note" ] && { echo "Formatting: $fmt_note"; echo; }
  echo "| Target | Result | Base | Candidate |"
  echo "| --- | --- | --- | --- |"
  for t in "${targets[@]}"; do
    b=$(cat "$out/base/$t.drv")
    c=$(cat "$out/cand/$t.drv")
    if [ "$c" = ERROR ] && [ "$b" = ERROR ]; then res="error in both"
    elif [ "$c" = ERROR ]; then res="**candidate error**"
    elif [ "$b" = ERROR ]; then res="fixed (base error)"
    elif [ "$b" = "$c" ]; then res=same
    else res="**changed**"
    fi
    echo "| \`$t\` | $res | \`$(basename "$b" | cut -c1-12)\` | \`$(basename "$c" | cut -c1-12)\` |"
  done
  echo
  if [ "${#values[@]}" -gt 0 ]; then
    echo "### Values"
    echo
    echo "Full values are in values-base.json and values-cand.json of the results artifact."
    echo
    echo "| Value | Result | Base | Candidate |"
    echo "| --- | --- | --- | --- |"
    for v in "${values[@]}"; do
      attr=$(value_name "$v")
      b=$(jq -c --arg a "$attr" 'if has($a) then .[$a] else "<error>" end' "$out/values-base.json")
      c=$(jq -c --arg a "$attr" 'if has($a) then .[$a] else "<error>" end' "$out/values-cand.json")
      if [ "$b" = "$c" ]; then res=same; else res="**changed**"; fi
      echo "| \`$attr\` | $res | \`$(echo "$b" | cut -c1-200 | sed 's/|/\\|/g')\` | \`$(echo "$c" | cut -c1-200 | sed 's/|/\\|/g')\` |"
    done
    echo
    for tree in base cand; do
      if [ -s "$out/values-$tree.err" ]; then
        echo "Messages of the values of $tree:"
        echo
        echo '```'
        tail -n 20 "$out/values-$tree.err"
        echo '```'
        echo
      fi
    done
  fi
  echo "### Evaluation errors and warnings"
  echo
  for tree in base cand; do
    # grep exits 1 when a tree has no messages, which pipefail would turn
    # into a failure of the whole run
    cat "$out/$tree"/*.err 2>/dev/null |
      { grep -E 'warning|error|trace' || true; } |
      sed -E "s#$work/$tree#<tree>#g; s#/nix/store/[a-z0-9]{32}-#/nix/store/…-#g" |
      sort -u >"$out/$tree.messages"
  done
  if cmp -s "$out/base.messages" "$out/cand.messages"; then
    echo "Same in both ($(wc -l <"$out/cand.messages") distinct lines):"
    echo
    echo '```'
    head -n 60 "$out/cand.messages"
    echo '```'
  else
    echo "Only in base:"
    echo
    echo '```'
    comm -23 "$out/base.messages" "$out/cand.messages" | head -n 60
    echo '```'
    echo
    echo "Only in candidate:"
    echo
    echo '```'
    comm -13 "$out/base.messages" "$out/cand.messages" | head -n 60
    echo '```'
  fi
  echo
  echo "Full messages per target are in base/*.err and cand/*.err of the results artifact."
} >"$r"

if [ "$mode" = linux ]; then
  {
    echo
    echo "### Lints"
    echo
    for tree in base cand; do
      (
        cd "$work/$tree"
        mapfile -t files < <(git ls-files '*.nix')
        nix run --quiet nixpkgs#nixfmt -- --check "${files[@]}" >"$out/$tree.nixfmt" 2>&1 || true
        nix run --quiet nixpkgs#deadnix -- "${files[@]}" >"$out/$tree.deadnix" 2>&1 || true
        nix run --quiet nixpkgs#statix -- check . >"$out/$tree.statix" 2>&1 || true
        mapfile -t scripts < <(git ls-files '*.sh')
        if [ "${#scripts[@]}" -gt 0 ]; then
          nix run --quiet nixpkgs#shellcheck -- "${scripts[@]}" >"$out/$tree.shellcheck" 2>&1 || true
        else
          : >"$out/$tree.shellcheck"
        fi
      )
    done
    for l in nixfmt deadnix statix shellcheck; do
      echo "- $l: base $(grep -c . "$out/base.$l" || true) lines, candidate $(grep -c . "$out/cand.$l" || true) lines"
    done
    echo
    echo "nixfmt on the candidate:"
    echo
    echo '```'
    head -n 40 "$out/cand.nixfmt"
    echo '```'
    echo
    echo "shellcheck on the candidate's $(cd "$work/cand" && git ls-files '*.sh' | tr '\n' ' '):"
    echo
    echo '```'
    head -n 40 "$out/cand.shellcheck"
    echo '```'
    echo
    echo "Full deadnix and statix output is in cand.deadnix and cand.statix of the results artifact."
  } >>"$r"
fi

if [ -n "$fmt_note" ]; then
  {
    echo
    echo "### Formatting"
    echo
    echo "$fmt_note"
    if grep -q . "$out/treefmt-check.log" 2>/dev/null && ! grep -q passed <<<"$fmt_note"; then
      echo
      echo "End of the log of the treefmt check:"
      echo
      echo '```'
      tail -n 60 "$out/treefmt-check.log"
      echo '```'
    fi
    for n in 1 2; do
      if [ -s "$out/fmt$n.diff" ]; then
        echo
        echo "Run $n of \`nix fmt\` changes (fmt$n.diff of the results artifact):"
        echo
        echo '```diff'
        head -n 200 "$out/fmt$n.diff"
        echo '```'
      fi
    done
  } >>"$r"
fi

# Both modes, so that the Darwin configurations get a nix-diff as well
{
  changed=()
  for t in "${targets[@]}"; do
    b=$(cat "$out/base/$t.drv")
    c=$(cat "$out/cand/$t.drv")
    if [ "$b" != ERROR ] && [ "$c" != ERROR ] && [ "$b" != "$c" ]; then
      changed+=("$t")
      nix run --quiet nixpkgs#nix-diff -- --color never "$b" "$c" >"$out/cand/$t.nix-diff" 2>&1 || true
    fi
  done
  if [ "${#changed[@]}" -gt 0 ]; then
    echo
    echo "### nix-diff of changed targets"
    for t in "${changed[@]}"; do
      echo
      echo "<details><summary>$t</summary>"
      echo
      echo '```'
      head -n 80 "$out/cand/$t.nix-diff"
      echo '```'
      echo "</details>"
    done
  fi
} >>"$r"
