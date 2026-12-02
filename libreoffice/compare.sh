#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Compares the results of the base and patched builds, unpacked in base/ and
# patched/.  The base build must show the three GCC warnings that the patches
# fix and the patched build none of them and no new one.  Every step must
# pass in both, and the UNO type databases, the TokenIDToStr dumps, and what
# pdfunzip makes of each PDF must match.
set -euo pipefail
status=0
fail() {
  echo "FAIL: $*" >&2
  status=1
}

# Compiler warnings of a build, without paths, line numbers, and colours,
# from the logs of the steps
warnings() {
  find "$1" -maxdepth 1 -name '*.log' ! -name nix-build.log -exec cat {} + |
    sed -E $'s/\x1b\\[[0-9;]*[mK]//g' |
    grep -E ':[0-9]+:[0-9]+: warning:' |
    sed -E 's|/build/libreoffice-[^/]*/||; s/:[0-9]+:[0-9]+: warning:/: warning:/' |
    sort -u || true
}

declare -A fixed=(
  [type-limits]="sqlbison.cxx: warning: comparison of unsigned expression in '>= 0' is always true"
  [yynerrs]="sourceprovider-parser.cxx: warning: variable 'yynerrs' set but not used"
  [noreturn]="pdfparse.cxx: warning: 'noreturn' function does return"
)

for v in base patched; do
  echo "== $v: $(cat "$v/bison-version.txt"), $(cat "$v/cxx-version.txt")"
  echo "== $v: step status"
  cat "$v/status.txt"
  if awk '$2 != 0 { bad = 1 } END { exit !bad }' "$v/status.txt"; then
    fail "$v: a step failed"
  fi
  warnings "$v" > "$v-warnings.txt"
  echo "== $v: $(wc -l < "$v-warnings.txt") compiler warnings"
  cat "$v-warnings.txt"
done

for key in "${!fixed[@]}"; do
  if grep -qF "${fixed[$key]}" base-warnings.txt; then
    echo "OK: base shows $key"
  else
    fail "base does not show $key"
  fi
  if grep -qF "${fixed[$key]}" patched-warnings.txt; then
    fail "patched still shows $key"
  else
    echo "OK: patched does not show $key"
  fi
done
new=$(comm -13 base-warnings.txt patched-warnings.txt)
if [ -n "$new" ]; then
  fail "patched shows new warnings:"
  echo "$new"
fi

same() {
  if cmp -s "base/$1" "patched/$1"; then
    echo "OK: $1 matches ($(wc -l < "base/$1") lines)"
  else
    fail "$1 differs"
    diff "base/$1" "patched/$1" | head -n 40 || true
  fi
}
same rdb.sha256
same tokenid-dump.txt
same pdfunzip.sha256
if [ "$(wc -l < base/tokenid-dump.txt)" -lt 4096 ]; then
  fail "the TokenIDToStr dump is short"
fi

echo "== test results"
for v in base patched; do
  for t in connectivity_commontools sdext_pdfimport; do
    printf '%s %s: ' "$v" "$t"
    grep -E '^OK \(' "$v/$t.test.log" || fail "$v $t has no OK line"
  done
done

echo "== pdfunzip exit codes"
for rc in base/pdfunzip/*.rc; do
  printf '%s base %s patched %s\n' "$(basename "$rc" .rc)" "$(cat "$rc")" \
    "$(cat "patched/pdfunzip/$(basename "$rc")")"
done
echo "== exceptions thrown and caught while pdfunzip ran"
for v in base patched; do
  echo "-- $v"
  sed -E 's/throw: //' "$v/pdfunzip-throws.txt" | c++filt -t
  grep -q parser_error <(c++filt -t < "$v/pdfunzip-throws.txt") ||
    fail "$v: no broken PDF threw a parser_error"
done
exit "$status"
