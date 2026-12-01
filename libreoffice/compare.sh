#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Compares the results of the base and patched builds, unpacked in base/ and
# patched/: the base build must show the -Wtype-limits warning of
# TokenIDToStr, the patched build must not, and both dumps of TokenIDToStr
# must match.
set -euo pipefail
status=0

for v in base patched; do
  echo "== $v: $(cat "$v/bison-version.txt"), $(cat "$v/cxx-version.txt")"
  echo "== $v: warnings in sqlbison.cxx"
  grep -E 'sqlbison\.cxx:[0-9]+:[0-9]+: warning' "$v/dbtools.log" | sort -u |
    tee "$v-sqlbison-warnings.txt" || true
done

if grep -q 'Wtype-limits' base-sqlbison-warnings.txt; then
  echo "OK: base build warns with -Wtype-limits"
else
  echo "FAIL: base build shows no -Wtype-limits warning" >&2
  status=1
fi
if grep -q 'Wtype-limits' patched-sqlbison-warnings.txt; then
  echo "FAIL: patched build still warns with -Wtype-limits" >&2
  status=1
else
  echo "OK: patched build shows no -Wtype-limits warning"
fi

echo "== the TokenIDToStr line in each generated parser"
grep -h 'yytname\[YYTRANSLATE' base/sqlbison.cxx patched/sqlbison.cxx

lines=$(wc -l < base/tokenid-dump.txt)
if [ "$lines" -lt 4096 ]; then
  echo "FAIL: base dump has only $lines lines" >&2
  status=1
fi
if cmp base/tokenid-dump.txt patched/tokenid-dump.txt; then
  echo "OK: TokenIDToStr dumps match ($lines lines)"
else
  echo "FAIL: TokenIDToStr dumps differ" >&2
  diff base/tokenid-dump.txt patched/tokenid-dump.txt | head -50
  status=1
fi
echo "== distinct strings in the dump: $(cut -f2 base/tokenid-dump.txt | sort -u | wc -l)"
tail -n 6 base/tokenid-dump.txt

echo "== test results"
for v in base patched; do
  grep -E '^OK \(|^Failures|Tests run' "$v/connectivity_commontools.test.log" |
    sed "s/^/$v: /" || echo "$v: no test summary" >&2
done
exit "$status"
