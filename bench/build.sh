#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Build milestone-2 clients and servers with the given profiles and time it.
#
#   build.sh OUT ITEM...
#
# An ITEM is client:PROFILE:NAME[:LEVEL,...] or server:PROFILE.  A client is
# built from scratch into a target directory of its own, then built again
# after a one-line change to client/src/main.rs and again after undoing it,
# which is the usual edit and rebuild.  wasm-bindgen turns the first build into OUT/sites/NAME, and
# wasm-opt at each LEVEL (such as Oz) into OUT/sites/NAME-LEVEL.  The dev
# server is built in milestone-2/target, which the cache keeps warm, and
# other servers from scratch, into OUT/bin/server-PROFILE.  Every step's
# time goes to OUT/builds.jsonl and its output to OUT/logs/.

set -euxo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
m2=$root/milestone-2
out=$(realpath -m "$1")
shift
mkdir -p "$out/sites" "$out/bin" "$out/logs"
scratch=${RUNNER_TEMP:-/tmp}/bench-build

# The WebAssembly features that rustc enables by default for
# wasm32-unknown-unknown, which wasm-opt must accept
features=(--enable-bulk-memory --enable-nontrapping-float-to-int
  --enable-sign-ext --enable-mutable-globals --enable-reference-types
  --enable-multivalue)

# Run a command with its output in OUT/logs/NAME.log, and set `seconds` to
# how long it took
timed() {
  local name=$1 start=$EPOCHREALTIME
  shift
  if ! "$@" > "$out/logs/$name.log" 2>&1; then
    tail -n 60 "$out/logs/$name.log"
    return 1
  fi
  seconds=$(awk -v s="$start" -v e="$EPOCHREALTIME" 'BEGIN { printf "%.1f", e - s }')
}

record() {
  echo "$1" | tee -a "$out/builds.jsonl"
}

profile_dir() {
  case $1 in
    dev) echo debug ;;
    *) echo "$1" ;;
  esac
}

build_client() {
  local profile=$1 name=$2 levels=${3:-} target level cold edit edit2 bindgen used
  target=$scratch/client-$profile
  rm -rf "$target"
  export CARGO_TARGET_DIR=$target
  cd "$m2/client"
  timed "client-$name-cold" cargo build --profile "$profile"
  cold=$seconds
  cp "$target/wasm32-unknown-unknown/$(profile_dir "$profile")/client.wasm" \
    "$scratch/$name.wasm"

  sed -i 's/Sending heartbeat/Sending a heartbeat/' src/main.rs
  timed "client-$name-edit" cargo build --profile "$profile"
  edit=$seconds
  sed -i 's/Sending a heartbeat/Sending heartbeat/' src/main.rs
  timed "client-$name-edit2" cargo build --profile "$profile"
  edit2=$seconds
  unset CARGO_TARGET_DIR
  du -sh "$target"
  rm -rf "$target"

  timed "bindgen-$name" wasm-bindgen --no-typescript --target web \
    --out-dir "$out/sites/$name" --out-name client "$scratch/$name.wasm"
  bindgen=$seconds
  record "{\"item\": \"client\", \"profile\": \"$profile\", \"variant\": \"$name\", \"cold_s\": $cold, \"edit_s\": $edit, \"edit2_s\": $edit2, \"bindgen_s\": $bindgen, \"rustc_wasm_bytes\": $(stat -c %s "$scratch/$name.wasm")}"
  rm "$scratch/$name.wasm"

  for level in ${levels//,/ }; do
    mkdir -p "$out/sites/$name-$level"
    cp "$out/sites/$name/client.js" "$out/sites/$name-$level/"
    # Fall back to every feature if the list above misses one
    used=listed
    if ! timed "wasm-opt-$name-$level" wasm-opt "-$level" "${features[@]}" \
      -o "$out/sites/$name-$level/client_bg.wasm" "$out/sites/$name/client_bg.wasm"; then
      used=all
      timed "wasm-opt-$name-$level-all" wasm-opt "-$level" --all-features \
        -o "$out/sites/$name-$level/client_bg.wasm" "$out/sites/$name/client_bg.wasm"
    fi
    record "{\"item\": \"wasm-opt\", \"variant\": \"$name-$level\", \"base\": \"$name\", \"level\": \"$level\", \"seconds\": $seconds, \"features\": \"$used\"}"
  done
}

build_server() {
  local profile=$1 target cache=cold
  if [ "$profile" = dev ]; then
    target=$m2/target
    cache=warm
  else
    target=$scratch/server-$profile
  fi
  export CARGO_TARGET_DIR=$target
  cd "$m2/server"
  timed "server-$profile" cargo build --profile "$profile"
  unset CARGO_TARGET_DIR
  cp "$target/$(profile_dir "$profile")/server" "$out/bin/server-$profile"
  record "{\"item\": \"server\", \"profile\": \"$profile\", \"seconds\": $seconds, \"target\": \"$cache\"}"
  if [ "$cache" = cold ]; then
    rm -rf "$target"
  fi
}

mkdir -p "$scratch"
{
  nproc
  lscpu | grep -E 'Model name|^CPU\(s\)'
  free -g
  df -h / "$scratch"
  rustc --version --verbose
  cargo --version
  wasm-bindgen --version
  wasm-opt --version
} > "$out/logs/environment.log" 2>&1 || true

for item in "$@"; do
  IFS=: read -r kind profile name levels <<< "$item"
  case $kind in
    client) build_client "$profile" "$name" "$levels" ;;
    server) build_server "$profile" ;;
    *) echo "unknown item $item" >&2; exit 2 ;;
  esac
  df -h / | tail -n 1
done

python3 "$root/bench/sizes.py" "$out/sites" | tee "$out/sizes.jsonl"
