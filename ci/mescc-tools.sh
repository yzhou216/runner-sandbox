#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds mescc-tools at MCT_REV (with the patches of patches/mescc-tools when
# VARIANT is "patched") and runs "make test".  Then links the AArch64 test
# program of the series with the hex2 that was built.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
. "$here/common.sh"
out=$root/out
mkdir -p "$out"
cd "$root"

set -x
clone_at https://github.com/oriansj/mescc-tools.git "$MCT_REV" mescc-tools "$root/patches/mescc-tools" |& tee "$out/clone.log" || exit 1
cd mescc-tools
git submodule update --init --quiet
git submodule status
make -j"$(nproc)" CC=gcc |& tee "$out/make.log" || exit 1
make test CC=gcc 2>&1 | tee "$out/make-test.log"
echo "MAKE-TEST exit ${PIPESTATUS[0]}"

# The same AArch64 program on the base: the words come out as bytes
mkdir -p "$out/aarch64"
if [ -f test/test14/hello.M1 ]; then
  src=test/test14/hello.M1
else
  cp "$root/ci/aarch64-words.M1" "$out/aarch64/hello.M1"
  src=$out/aarch64/hello.M1
fi
./bin/M1 --little-endian --architecture aarch64 -f "$src" -o "$out/aarch64/hello.hex2"
./bin/hex2 --little-endian --architecture aarch64 --base-address 0x600000 \
  -f M2libc/aarch64/ELF-aarch64.hex2 -f "$out/aarch64/hello.hex2" -o "$out/aarch64/hello"
xxd "$out/aarch64/hello" | tail -3
if [ "$(uname -m)" = aarch64 ]; then
  "$out/aarch64/hello"
  echo "AARCH64-HELLO exit $?"
fi
