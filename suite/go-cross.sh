#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs `go vet ./...` and `go build ./...` with CGO_ENABLED=0 for other
# targets than the runner's:
#
#   suite/go-cross.sh SOURCE_DIR OUT_DIR
#
# The first targets match neither or only part of the build constraint of
# internal/cmd/async_unix.go; the rest are the Unix systems that it names,
# which the flake's dist check only builds.  OUT_DIR gets one log per target
# and step, the files that internal/cmd compiles for each target, and
# summary.tsv.  It exits 1 if any step failed.
set -uo pipefail
src=$1 out=$(mkdir -p "$2" && cd "$2" && pwd)
targets=(
  solaris/amd64 illumos/amd64 aix/ppc64 dragonfly/amd64 windows/amd64 plan9/amd64
  darwin/arm64 freebsd/amd64 netbsd/amd64 openbsd/amd64
)
cd "$src" || exit 1
go version > "$out/versions.txt"

status=0
: > "$out/summary.tsv"
for target in "${targets[@]}"; do
  export CGO_ENABLED=0 GOOS=${target%/*} GOARCH=${target#*/}
  name=$GOOS-$GOARCH
  go list -f '{{join .GoFiles " "}}' ./internal/cmd > "$out/files-$name.txt" 2>&1
  async=$(tr ' ' '\n' < "$out/files-$name.txt" | grep '^async' | tr '\n' ' ')
  row=$target
  for step in vet build; do
    if go "$step" ./... > "$out/$step-$name.log" 2>&1; then
      row+=$'\t'pass
    else
      row+=$'\t'FAIL status=1
    fi
  done
  printf '%s\t%s\n' "$row" "${async:--}" | tee -a "$out/summary.tsv"
done
unset CGO_ENABLED GOOS GOARCH

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### go vet and go build of $src"
    echo
    echo '| target | vet | build | async files |'
    echo '| --- | --- | --- | --- |'
    awk -F '\t' '{printf "| %s | %s | %s | %s |\n", $1, $2, $3, $4}' "$out/summary.tsv"
  } >> "$GITHUB_STEP_SUMMARY"
fi
exit "$status"
