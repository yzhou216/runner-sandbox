#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Like mes.sh, for the wip-aarch64 branch of Mes: hex2 needs word mode for
# AArch64, so patches/mescc-tools is applied to mescc-tools in both variants.
# Builds GNU Mes at MES_REV (with the patches of PATCHDIR when VARIANT is
# "patched") and runs "make check".  MES_URL defaults to Codeberg.  Needs
# guile, gcc and make on the host.  Writes logs to out/.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
. "$here/common.sh"
out=$root/out
mkdir -p "$out"
work=$root/work
mkdir -p "$work"
cd "$work"

set -x
# mescc-tools, for M1, hex2 and blood-elf
git clone --quiet https://github.com/oriansj/mescc-tools.git mescc-tools
git -C mescc-tools checkout --quiet "$MCT_REV"
git -C mescc-tools submodule update --init --quiet
git -C mescc-tools -c user.name=ci -c user.email=ci@example.invalid am --quiet "$root"/patches/mescc-tools/0*.patch || exit 1
make -C mescc-tools -j"$(nproc)" M1 hex2 blood-elf get_machine kaem > "$out/mescc-tools.log" 2>&1 || { tail -30 "$out/mescc-tools.log"; exit 1; }
mkdir -p bin && cp mescc-tools/bin/* bin/

# nyacc 1.00.2, a Guile library; Mes needs c99-len-v, which nyacc 3.00.0
# no longer defines (3.01.0 and 2.02.4 do)
curl -fsSL -o nyacc.tar.gz https://download.savannah.gnu.org/releases/nyacc/nyacc-1.00.2.tar.gz
sha256sum nyacc.tar.gz | tee "$out/nyacc.sha256"
mkdir nyacc-src && tar xf nyacc.tar.gz -C nyacc-src --strip-components=1
(cd nyacc-src && ./configure --prefix="$work/nyacc" > "$out/nyacc-configure.log" 2>&1 &&
	make -C module -j"$(nproc)" > "$out/nyacc-make.log" 2>&1 &&
	make -C module install SITE_SCM_DIR="$work/nyacc/share/guile/site/3.0" \
		SITE_SCM_GO_DIR="$work/nyacc/lib/guile/3.0/site-ccache" > "$out/nyacc-install.log" 2>&1) ||
	{ tail -30 "$out"/nyacc-*.log; exit 1; }
export GUILE_LOAD_PATH=$work/nyacc/share/guile/site/3.0
export GUILE_LOAD_COMPILED_PATH=$work/nyacc/lib/guile/3.0/site-ccache
export GUILE_AUTO_COMPILE=0
guile --version | head -1
guile -c '(use-modules (nyacc lalr)) (display *nyacc-version*) (newline)'

export PATH=$work/bin:$PATH
clone_at "${MES_URL:-https://codeberg.org/mes/mes.git}" "$MES_REV" mes "$root/${PATCHDIR:-patches/mes}" |& tee "$out/clone.log" || exit 1
cd mes
./configure --prefix="$work/prefix" CFLAGS=-fno-stack-protector |& tee "$out/configure.log" || exit 1
make -j"$(nproc)" |& tee "$out/make.log" || exit 1
set +x
start=$(date +%s)
make check -j1 2>&1 | tee "$out/make-check.log"
rc=${PIPESTATUS[0]}
echo "MAKE-CHECK exit $rc in $(($(date +%s) - start)) s"
for f in test-suite.log tests/*.log lib/tests/*/*.log; do :; done
find . -name '*.log' -newer "$out/make.log" -size -2000k | head -100 | tar cf "$out/test-logs.tar" -T - 2>/dev/null || true
grep -E "^(PASS|FAIL|XFAIL|XPASS|SKIP|ERROR)" "$out/make-check.log" | sort | uniq -c | sort -rn | head -5
grep -E "^(FAIL|ERROR)" "$out/make-check.log" | head -50
exit "$rc"
