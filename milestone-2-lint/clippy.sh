#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs Clippy over the workspace in the current directory with lint groups
# beyond the default set, natively for every member and for wasm32 for the
# client and common, and writes JSON diagnostics to $OUT/clippy-<group>-<platform>.json.
# A run that fails is logged in $OUT/status.txt and does not stop the others.
set -uo pipefail
out=${OUT:?}
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"

restriction=(
  -W clippy::unwrap_used -W clippy::expect_used -W clippy::indexing_slicing
  -W clippy::as_conversions -W clippy::cast_possible_truncation
  -W clippy::cast_sign_loss -W clippy::cast_possible_wrap -W clippy::panic
  -W clippy::todo -W clippy::unimplemented -W clippy::unreachable
  -W clippy::dbg_macro -W clippy::print_stdout -W clippy::print_stderr
)

clippy() { # group platform -- clippy flags
  local group=$1 platform=$2 targets
  shift 3
  case $platform in
    # The client binary builds only for wasm32, so keep going past it
    native) targets=(--workspace --keep-going) ;;
    wasm) targets=(-p client -p common --target wasm32-unknown-unknown) ;;
  esac
  # Fresh diagnostics for every set of flags, without rebuilding dependencies
  find common/src server/src client/src -name '*.rs' -exec touch {} +
  cargo clippy "${targets[@]}" --message-format=json -- "$@" \
    > "$out/clippy-$group-$platform.json" 2> "$out/clippy-$group-$platform.err"
  local status=$?
  echo "clippy $group $platform: exit $status, $(grep -c '"compiler-message"' "$out/clippy-$group-$platform.json") messages" |
    tee -a "$out/status.txt"
}

for platform in native wasm; do
  clippy default "$platform" --
  clippy pedantic "$platform" -- -W clippy::pedantic
  clippy nursery "$platform" -- -W clippy::nursery
  clippy restriction "$platform" -- "${restriction[@]}"
  # Thresholds of 1 report the length and cognitive complexity of every function
  CLIPPY_CONF_DIR=$here/floor clippy complexity "$platform" -- \
    -A clippy::all -W clippy::too_many_lines -W clippy::cognitive_complexity
done
