#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Compare the build of master (m/) with that of catalog-keys (c/)
set -o errexit -o nounset -o pipefail
cd "${1:?root}"
r=report
mkdir -p $r
echo "== files only in one side (dist/ftp, build/stamps, build/meta, build/logs)" | tee $r/compare.txt
for d in dist/ftp build/stamps build/meta build/logs build/ly; do
  diff <(cd m && find $d -type f | sort) <(cd c && find $d -type f | sort) || true
done | tee -a $r/compare.txt
echo "== dist/ftp files that differ" | tee -a $r/compare.txt
(cd m && find dist/ftp -type f | sort) | while read -r f; do
  [[ -f c/$f ]] && ! cmp -s "m/$f" "c/$f" && echo "$f"
done | tee -a $r/compare.txt || true
echo "== build/ly files that differ" | tee -a $r/compare.txt
(cd m && find build/ly -type f | sort) | while read -r f; do
  [[ -f c/$f ]] && ! cmp -s "m/$f" "c/$f" && echo "$f"
done | tee -a $r/compare.txt || true
echo "== stamps: diff without the engrave-piece.sh line" | tee -a $r/compare.txt
(cd m && find build/stamps -type f | sort) | while read -r f; do
  [[ -f c/$f ]] || continue
  if ! diff -q <(grep -v ' build-aux/engrave-piece.sh$' "m/$f") <(grep -v ' build-aux/engrave-piece.sh$' "c/$f") >/dev/null; then
    echo "--- $f"; diff <(grep -v ' build-aux/engrave-piece.sh$' "m/$f") <(grep -v ' build-aux/engrave-piece.sh$' "c/$f") || true
  fi
done | tee -a $r/compare.txt
echo "== engrave-piece.sh lines of the stamps, distinct, per side" | tee -a $r/compare.txt
for s in m c; do echo "$s:"; find $s/build/stamps -name "*.stamp" -exec cat {} + | grep ' build-aux/engrave-piece.sh$' | sort | uniq -c; done | tee -a $r/compare.txt
echo "== meta: diff without seconds" | tee -a $r/compare.txt
(cd m && find build/meta -type f | sort) | while read -r f; do
  [[ -f c/$f ]] || continue
  if ! diff -q <(grep -v 'seconds' "m/$f") <(grep -v 'seconds' "c/$f") >/dev/null; then
    echo "--- $f"; diff <(grep -v 'seconds' "m/$f") <(grep -v 'seconds' "c/$f") || true
  fi
done | tee -a $r/compare.txt
echo "== logs that differ" | tee -a $r/compare.txt
(cd m && find build/logs -type f | sort) | while read -r f; do
  [[ -f c/$f ]] || continue
  if ! diff -q <(grep -v -e "^Fontconfig error" -e "/.cache/fontconfig" -e "^\$" "m/$f") <(grep -v -e "^Fontconfig error" -e "/.cache/fontconfig" -e "^\$" "c/$f") >/dev/null; then echo "--- $f"; diff "m/$f" "c/$f" || true; fi
done | tee -a $r/compare.txt
echo "== status counts" | tee -a $r/compare.txt
for s in m c; do echo "$s: $(grep -rl '(status . failed)' $s/build/meta | wc -l) failed of $(find $s/build/meta -name '*.scm' | wc -l)"; done | tee -a $r/compare.txt
