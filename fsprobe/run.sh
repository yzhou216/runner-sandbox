#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# usage: run.sh <full|serial> <outdir>
set -euo pipefail
profile=$1
out=$2
bin=$PWD/target/release/fsprobe
mkdir -p "$out"

one() {
  # args: watch mode rm kind wait age rep
  local name="$1-$2-rm$3-$4-w$5-a$6-r$7"
  "$bin" "$1" "$2" "$3" "$4" "$5" "$6" > "$out/$name.log" 2>&1 || echo "FAILED $name" >> "$out/failed.txt"
}
export -f one
export bin out

jobs() {
  case $profile in
  full)
    for rep in 1 2 3; do
      for rm in b c; do
        for kind in raw deb nocache; do
          for watch in c b a; do echo "$watch one $rm $kind 1500 0 $rep"; done
          for watch in abc bc ab; do
            for mode in one each; do echo "$watch $mode $rm $kind 1500 0 $rep"; done
          done
        done
      done
    done ;;
  serial)
    for rep in 1 2 3; do
      for wait in 1500 200; do
        for age in 0 5; do
          for rm in b c; do
            for watch in c b; do echo "$watch one $rm both $wait $age $rep"; done
            echo "abc each $rm both $wait $age $rep"
          done
        done
      done
    done ;;
  esac
}

if [ "$profile" = full ]; then
  jobs | xargs -P 4 -L 1 bash -c 'one "$@"' _
else
  jobs | while read -r line; do one $line; done
fi
cat "$out"/*.log | grep '^RESULT' | sort > "$out/results.txt"
wc -l "$out/results.txt"
