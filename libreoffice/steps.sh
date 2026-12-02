# shellcheck shell=bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Sourced by the buildPhase of check.nix in the configured LibreOffice tree.
# Builds the libraries that hold the three warnings, runs the tests that use
# them, and runs pdfunzip on good and broken PDFs.  Everything goes to
# $results, and the exit status of each step to $results/status.txt, so a
# failing step leaves the others' results.  check.nix sets throwlog to the
# path of throwlog.cxx.

# Stdenv sets makeFlags and check.nix sets throwlog
# shellcheck disable=SC2154

# Go on after failures; the end restores the strict mode of stdenv
set +e +o pipefail

results=$NIX_BUILD_TOP/results
mkdir -p "$results/pdfunzip"
: > "$results/status.txt"

# Runs a command with its output in the Nix log and in $results/NAME.log and
# records its status; a failure also prints the error lines of the log
step() {
  local name=$1 rc
  shift
  echo "== $name: $*"
  "$@" 2>&1 | tee "$results/$name.log"
  rc=${PIPESTATUS[0]}
  printf '%s %s\n' "$name" "$rc" >> "$results/status.txt"
  echo "== $name: exit $rc"
  if [ "$rc" -ne 0 ]; then
    grep -n -E 'Error|error:|No rule|\*\*\*' "$results/$name.log" | head -n 40
  fi
}

lo_make() {
  make -j"$NIX_BUILD_CORES" "${makeFlags[@]}" "$@"
}

bison --version | head -n 1 > "$results/bison-version.txt"
$CXX --version | head -n 1 > "$results/cxx-version.txt"

# One make per goal: the top-level Makefile runs a gbuild for each goal, and
# parallel ones race, such as two applying the same patches to libeot
for goal in Library_dbtools Library_unoidl Executable_unoidl-write \
  Library_pdfimport Executable_pdfunzip; do
  step "build-$goal" lo_make "$goal"
done
cp workdir/YaccTarget/connectivity/source/parse/sqlbison.cxx \
  workdir/YaccTarget/unoidl/source/sourceprovider-parser.cxx "$results/" || true
find workdir/UnoApiTarget -name '*.rdb' | sort | xargs -r sha256sum \
  > "$results/rdb.sha256"

step unoidl-write-test lo_make CustomTarget_unoidl/unoidl-write_test

export TOKENID_DUMP=$results/tokenid-dump.txt
step commontools lo_make CppunitTest_connectivity_commontools
cp workdir/CppunitTest/connectivity_commontools.test.log "$results/" || true

step pdfimport lo_make CppunitTest_sdext_pdfimport
cp workdir/CppunitTest/sdext_pdfimport.test.log "$results/" || true

# pdfunzip parses each PDF with pdfparse::PDFReader, whose parse errors throw
# and are caught; throwlog.so logs every throw, caught or not
$CXX -O2 -shared -fPIC -o "$NIX_BUILD_TOP/throwlog.so" "$throwlog" -ldl
pdfs=$NIX_BUILD_TOP/pdfs
mkdir -p "$pdfs"
cp sdext/qa/unit/data/*.pdf "$pdfs/"
head -c 700 sdext/qa/unit/data/testSpace.pdf > "$pdfs/broken-truncated.pdf"
printf '%%PDF-1.4\nendobj\n%%%%EOF\n' > "$pdfs/broken-endobj.pdf"
printf '%%PDF-1.4\n1 0 obj\n>>\nendobj\n' > "$pdfs/broken-dict-end.pdf"
printf '%%PDF-1.4\n1 0 obj\n]\nendobj\n' > "$pdfs/broken-array-end.pdf"
printf '%%PDF-1.4\nstream\nabc\nendstream\n' > "$pdfs/broken-stream.pdf"
printf '%%PDF-1.4\n1 0 obj\n<< >>\nstream\nabc\nendstream\nstream\nabc\nendstream\nendobj\n' \
  > "$pdfs/broken-two-streams.pdf"
printf '%%PDF-1.4\n1 0 obj\ntrailer\n<< >>\nendobj\n' > "$pdfs/broken-trailer.pdf"
printf '%%PDF-1.4\n%%%%EOF\n' > "$pdfs/broken-eof.pdf"

pdfunzip=$(find workdir instdir -name pdfunzip -type f -perm -u+x | head -n 1)
echo "pdfunzip: ${pdfunzip:-not found}"
for pdf in "$pdfs"/*.pdf; do
  name=$(basename "$pdf" .pdf)
  rc=0
  LD_PRELOAD=$NIX_BUILD_TOP/throwlog.so LD_LIBRARY_PATH=$PWD/instdir/program \
    "$pdfunzip" "$pdf" "$results/pdfunzip/$name.out" \
    > "$results/pdfunzip/$name.stdout" 2> "$results/pdfunzip/$name.stderr" || rc=$?
  echo "$rc" > "$results/pdfunzip/$name.rc"
done
(cd "$results/pdfunzip" && sha256sum ./*.out ./*.stdout ./*.rc > ../pdfunzip.sha256) || true
grep -h '^throw: ' "$results"/pdfunzip/*.stderr | sort | uniq -c \
  > "$results/pdfunzip-throws.txt" || true
cat "$results/status.txt" "$results/pdfunzip-throws.txt"
set -e -o pipefail
