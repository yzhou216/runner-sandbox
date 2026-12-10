#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds TinyCC at TCC_REV (with the patches of patches/tinycc when VARIANT
# is "patched"), runs its tests, and checks each fix of the series.  Every
# check logs PASS or FAIL as "CHECK <name>: <result>" and the script exits 0,
# so that one failed check does not hide the others.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
. "$here/common.sh"
out=$root/out
mkdir -p "$out"
cd "$root"

cpu=$(uname -m)
case $cpu in
  aarch64) triple=aarch64-linux-musl; musl_cpu=aarch64 ;;
  riscv64) triple=riscv64-linux-musl; musl_cpu=riscv64 ;;
  *) echo "unsupported $cpu"; exit 2 ;;
esac

check() { # name, command...
  local name=$1; shift
  if "$@" >"$out/check-$name.log" 2>&1; then
    echo "CHECK $name: PASS"
  else
    echo "CHECK $name: FAIL"
    tail -n 15 "$out/check-$name.log" | sed 's/^/    /'
  fi
}

set -x
clone_at https://repo.or.cz/tinycc.git "$TCC_REV" tinycc "$root/patches/tinycc" |& tee "$out/clone.log" || exit 1
cd tinycc
git log -1 --format=%H > "$out/head.txt"

# Build with the host compiler and run the test suite
./configure --cc=gcc |& tee "$out/configure.log" || exit 1
make -j"$(nproc)" |& tee "$out/make.log" || exit 1
make test -k -j1 |& tee "$out/make-test.log"
echo "MAKE-TEST exit ${PIPESTATUS[0]}"
grep -E "^(\*\*\*|make.*Error|.* FAIL)" "$out/make-test.log" | head -20

cd "$root"
set +x

# A tcc that targets musl, for static links
dpkg -L musl-dev | grep -E "/(stdlib\.h|libc\.a|crt1\.o)$" | tee "$out/musl-files.txt"
musl_inc=$(dirname "$(grep "/stdlib\.h$" "$out/musl-files.txt" | head -1)")
musl_lib=$(dirname "$(grep "/libc\.a$" "$out/musl-files.txt" | head -1)")
musl_crt=$(dirname "$(grep "/crt1\.o$" "$out/musl-files.txt" | head -1)")
echo "musl: $musl_inc $musl_lib $musl_crt"
# A copy of the tree: the in-tree build above left a config.h that shadows
# the one of an out-of-tree build
cp -a "$root/tinycc" "$root/tinycc-musl" && cd "$root/tinycc-musl" && make distclean > /dev/null 2>&1
./configure --cc=gcc --config-musl \
  --sysincludepaths=$musl_inc:$root/tinycc-musl/include \
  --libpaths="{B}:$musl_lib" \
  --crtprefix=$musl_crt \
  --elfinterp=/lib/ld-musl-$musl_cpu.so.1 > "$out/configure-musl.log" 2>&1
make -j"$(nproc)" tcc libtcc1.a > "$out/make-musl.log" 2>&1 || { tail -30 "$out/make-musl.log"; }
ls -l tcc libtcc1.a
tccm=$PWD
cd "$root"

work=$root/work
mkdir -p "$work"

# Static link: libtcc1 calls memmove, so a program that only needs strtold
cat > "$work/strtold.c" <<'EOT'
#include <stdlib.h>
int main(void)
{
    return strtold("1", 0) == 1.0L ? 0 : 1;
}
EOT
$tccm/tcc -B$tccm -vv -E $work/strtold.c 2>&1 | head -40 > "$out/tcc-vv.log"
check static-libc-after-libtcc1 bash -c "
  set -ex
  cd $work
  $tccm/tcc -B$tccm -static strtold.c -o strtold
  ./strtold"

# Static link of an aggregate copy that only libtcc1 resolves
cat > "$work/frexpl.c" <<'EOT'
#include <math.h>
int main(void)
{
    int e;
    long double m = frexpl(8.0L, &e);
    return (m == 0.5L && e == 4) ? 0 : 1;
}
EOT
check static-frexpl bash -c "
  set -ex
  cd $work
  $tccm/tcc -B$tccm -static frexpl.c -o frexpl -lm
  ./frexpl"

# Only libtcc1 needs memset here.  A libc with the start function and memset
# in separate archive members: the first search of libc takes the start
# function, and only a second search, after libtcc1, finds memset.  The
# check links and does not run the program.
mkdir -p "$work/fakelibc"
cat > "$work/fakelibc/start.c" <<'EOT2'
int __libc_start_main(int (*main_function)(void), int argc, char **argv)
{
    return main_function();
}
EOT2
cat > "$work/fakelibc/memset.c" <<'EOT2'
void *memset(void *s, int c, unsigned long n)
{
    unsigned char *p = s;
    while (n--)
        *p++ = c;
    return s;
}
EOT2
cat > "$work/only-libtcc1.c" <<'EOT2'
int main(void)
{
    volatile long double x = 3.0L;
    return x * x == 9.0L ? 0 : 1;
}
EOT2
check static-only-libtcc1-needs-memset bash -c "
  set -ex
  cd $work/fakelibc
  $tccm/tcc -B$tccm -c start.c
  $tccm/tcc -B$tccm -c memset.c
  rm -f libc.a
  $tccm/tcc -ar rcs libc.a start.o memset.o
  cd $work
  $tccm/tcc -B$tccm -static -L$work/fakelibc only-libtcc1.c -o only-libtcc1"

if [ "$cpu" = aarch64 ]; then
  # wchar_t of musl is unsigned on aarch64: L'x' must have the same type
  cat > "$work/wchar.c" <<'EOT'
#include <stddef.h>
#include <stdint.h>
#include <wchar.h>
_Static_assert(__builtin_types_compatible_p(__typeof__(L'a'), wchar_t),
               "L'a' is not a wchar_t");
_Static_assert(__builtin_types_compatible_p(__typeof__(L"a"[0]), wchar_t),
               "L\"a\" is not an array of wchar_t");
_Static_assert((((wchar_t) -1) < 0) == (WCHAR_MIN < 0),
               "WCHAR_MIN does not match wchar_t");
int main(void) { return 0; }
EOT
  check wchar-musl bash -c "
    set -ex
    cd $work
    $tccm/tcc -B$tccm -static wchar.c -o wchar
    ./wchar"

  # The assembler pads code with NOPs
  cat > "$work/pad.s" <<'EOT'
.text
nop
.p2align 4
ret
.balign 16
ret
EOT
  check arm64-nop-padding bash -c "
    set -ex
    cd $work
    $tccm/tcc -c pad.s -o pad-tcc.o
    as pad.s -o pad-gas.o
    objdump -d pad-tcc.o | tail -n +7 | cut -f2- > tcc.dis
    objdump -d pad-gas.o | tail -n +7 | cut -f2- > gas.dis
    cat tcc.dis
    diff tcc.dis gas.dis"
else
  # The riscv64 assembly files of musl assemble with tcc
  musl_ver=1.2.6
  mkdir -p "$work/musl" && cd "$work/musl"
  curl -fsSL --retry 3 --connect-timeout 30 -o musl-$musl_ver.tar.gz https://github.com/kraj/musl/archive/refs/tags/v$musl_ver.tar.gz
  sha256sum musl-$musl_ver.tar.gz | tee "$out/musl.sha256"
  mkdir musl-$musl_ver && tar xf musl-$musl_ver.tar.gz --strip-components=1 -C musl-$musl_ver
  cd musl-$musl_ver
  inc="-Iarch/riscv64 -Iarch/generic -Isrc/internal -Iinclude"
  for f in $(find src -path '*riscv64*' \( -name '*.s' -o -name '*.S' \) | sort); do
    n=$(echo "$f" | tr / _)
    check "musl-asm-$n" bash -c "
      set -ex
      $tccm/tcc -B$tccm $inc -c $f -o $work/$n.tcc.o
      objdump -d -M no-aliases $work/$n.tcc.o | tail -n +7 | cut -f2- > $work/$n.tcc.dis"
  done
  # call links ra: sigsetjmp tail-calls setjmp, so the jalr must write ra
  check call-link-ra bash -c "
    set -ex
    grep -E 'jalr' $work/src_signal_riscv64_sigsetjmp.s.tcc.dis
    ! grep -E 'jalr[[:space:]]+zero,0\(ra\)' $work/src_signal_riscv64_sigsetjmp.s.tcc.dis"
  # Encodings against GNU as
  cat > "$work/enc.s" <<'EOT'
.text
sraw a0, a1, a2
sraiw a0, a1, 3
add sp, sp, -16
and a0, a1, 15
fscsr t1
fsrm t1
fsflags t1
fscsr a0, t1
EOT
  check encodings bash -c "
    set -ex
    cd $work
    $tccm/tcc -B$tccm -c enc.s -o enc-tcc.o
    as enc.s -o enc-gas.o
    objdump -d -M no-aliases enc-tcc.o | tail -n +7 | cut -f2- > enc-tcc.dis
    objdump -d -M no-aliases enc-gas.o | tail -n +7 | cut -f2- > enc-gas.dis
    cat enc-gas.dis
    diff enc-tcc.dis enc-gas.dis"
  cd "$root"

  # In-tree riscv64 test
  if [ -f tinycc/tests/tests2/160_riscv_asm_gnu_forms.c ]; then
    check tests2-160 make -C tinycc/tests/tests2 160_riscv_asm_gnu_forms.test
  fi
fi
