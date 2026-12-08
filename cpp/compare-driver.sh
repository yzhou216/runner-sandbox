# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Preprocess the Haskell modules of base, haskell98 and the compiler in a GHC
# 6.2.2 source tree as GHC's driver does (unlit first for .lhs, run in the
# module's own directory with its relative path, then the C preprocessor in
# traditional mode), with gcc as C and with clang as assembler-with-cpp, and
# list the lines whose layout column or tokens differ.  Both outputs are
# normalised with cppnorm-all.sh and layoutnorm.sh, which keep each line's
# layout column and the lines that #include brings in.  The tree must hold the
# generated files (primop-*.hs-incl, the parsers, config.h).
#   TREE      GHC 6.2.2 source tree
#   OUTDIR    receives the logs and, for MODULES, the preprocessed outputs
#   MODULES   dir:path pairs, such as ghc/compiler:prelude/PrimOp.lhs; all
#             modules of the build when none is given
#   EXTRA     extra cpp flags in the environment, such as -DDEBUG
#   DIFFDIR   when set, receives the inputs and outputs of the modules that differ
#   GCC, CLANG  the compilers, default gcc and clang
#   bash compare-driver.sh TREE OUTDIR [MODULES...]
set -u
t=$(realpath "$1"); o=$(realpath -m "$2"); shift 2
here=$(dirname "$(realpath "$0")")
gcc=${GCC:-gcc}; clang=${CLANG:-clang}; extra=${EXTRA:-}
mkdir -p "$o"
cc -std=gnu89 -w -include string.h "$t/ghc/utils/unlit/unlit.c" -o "$o/unlit" || exit 1

defs="-D__HASKELL1__=5 -D__GLASGOW_HASKELL__=602 -D__HASKELL98__ -D__CONCURRENT_HASKELL__ -DOMIT_NATIVE_CODEGEN $extra"

if [ $# -gt 0 ]; then
  mods=("$@"); keep=1
else
  mods=(); keep=0
  for d in libraries/base libraries/haskell98 ghc/compiler; do
    while IFS= read -r f; do mods+=("$d:$f"); done < <(
      cd "$t/$d" && find . \( -path ./nativeGen -o -path ./ghci \) -prune -o \
        \( -name '*.hs' -o -name '*.lhs' \) -print | sed 's|^\./||' | sort)
  done
fi

n=0; same=0; bad=0
for m in "${mods[@]}"; do
  d=${m%%:*}; f=${m#*:}
  inc="-I$t/ghc/includes -I$t/libraries/base/include"
  [ "$d" = ghc/compiler ] && inc="-I. -IcodeGen -InativeGen -Iparser $inc"
  cd "$t/$d" || exit 1
  src=$f
  case $f in
    *.lhs) "$o/unlit" -h "$f" "$f" "$o/u.hs" || { echo "unlit fails: $m"; bad=$((bad + 1)); continue; }
           src=$o/u.hs ;;
  esac
  # shellcheck disable=SC2086 # The flags are words
  $gcc -E -undef -traditional $defs $inc -x c "$src" -o "$o/g" 2> "$o/g.err" ||
    { echo "gcc fails: $m"; head -3 "$o/g.err"; bad=$((bad + 1)); continue; }
  # shellcheck disable=SC2086
  $clang -E -undef -traditional $defs $inc -x assembler-with-cpp "$src" -o "$o/c" 2> "$o/c.err" ||
    { echo "clang fails: $m"; head -3 "$o/c.err"; bad=$((bad + 1)); continue; }
  n=$((n + 1))
  bash "$here/cppnorm-all.sh" "$o/g" | bash "$here/layoutnorm.sh" > "$o/g.l"
  bash "$here/cppnorm-all.sh" "$o/c" | bash "$here/layoutnorm.sh" > "$o/c.l"
  if cmp -s "$o/g.l" "$o/c.l"; then
    same=$((same + 1)); echo "same: $m ($(wc -l < "$o/g.l") lines)"
  else
    echo "== DIFFERENT: $m"
    diff -U1 "$o/g.l" "$o/c.l" | grep '^[-+@]' | cut -c1-200 | head -"${DIFFLINES:-40}"
    if [ -n "${DIFFDIR:-}" ]; then
      mkdir -p "$DIFFDIR"; base=$(realpath -m "$DIFFDIR")/$(echo "$d/$f" | tr / _)
      cp "$o/g" "$base.gcc.i"; cp "$o/c" "$base.clang.i"; cp "$o/g.l" "$base.gcc.l"; cp "$o/c.l" "$base.clang.l"; cp "$src" "$base.in"
    fi
  fi
  if [ "$keep" = 1 ]; then
    base=$o/$(echo "$f" | tr / _)
    cp "$o/g" "$base.gcc.i"; cp "$o/c" "$base.clang.i"
    cp "$o/g.l" "$base.gcc.l"; cp "$o/c.l" "$base.clang.l"
    diff -U1 "$o/g.l" "$o/c.l" > "$base.diff" || true
  fi
done
echo "compared $n modules (extra flags: ${extra:-none}), same layout and tokens $same, failed $bad"
[ "$bad" -eq 0 ] || exit 1
[ "$same" -eq "$n" ] || exit 4
