#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds the aarch64 branch of Aleksi Hannula's tinycc at ALEKSI_TCC_REV
# (with patches/tinycc-aleksi when VARIANT is "patched"), runs "make test",
# and checks that the assembler pads code with NOPs like GNU as.  Logs
# "CHECK <name>: PASS or FAIL" and exits 0 after the checks.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
. "$here/common.sh"
out=$root/out
mkdir -p "$out"
cd "$root"

set -x
clone_at "$ALEKSI_TCC_URL" "$ALEKSI_TCC_REV" tinycc "$root/patches/tinycc-aleksi" |& tee "$out/clone.log" || exit 1
# arm64-asm.c calls assert without including assert.h, so the link fails, and tccrun.c needs _GNU_SOURCE for environ
cd tinycc
./configure --cc=gcc --extra-cflags="-Wall -O2 -include assert.h -D_GNU_SOURCE" |& tee "$out/configure.log" || exit 1
make -j"$(nproc)" |& tee "$out/make.log" || exit 1
make test -k -j1 |& tee "$out/make-test.log"
echo "MAKE-TEST exit ${PIPESTATUS[0]}"
grep -E "^(\*\*\*|make.*Error|.* FAIL)" "$out/make-test.log" | head -20
tccm=$PWD
cd "$root"
set +x

work=$root/work
mkdir -p "$work"
cat > "$work/pad.s" <<'EOT'
.text
nop
.p2align 4
ret
.balign 16
ret
EOT
if bash -c "
    set -ex
    cd $work
    $tccm/tcc -B$tccm -c pad.s -o pad-tcc.o
    as pad.s -o pad-gas.o
    objdump -d pad-tcc.o | tail -n +7 | cut -f2- > tcc.dis
    objdump -d pad-gas.o | tail -n +7 | cut -f2- > gas.dis
    cat tcc.dis
    diff tcc.dis gas.dis" > "$out/check-arm64-nop-padding.log" 2>&1; then
  echo "CHECK arm64-nop-padding: PASS"
else
  echo "CHECK arm64-nop-padding: FAIL"
  tail -n 15 "$out/check-arm64-nop-padding.log" | sed 's/^/    /'
fi
