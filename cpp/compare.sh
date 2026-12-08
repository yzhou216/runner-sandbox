# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Preprocess the Haskell modules of base, haskell98 and the compiler in a GHC
# 6.2.2 source tree as GHC's driver does, with gcc as C and with clang as
# assembler-with-cpp, and list the lines whose layout column or tokens differ,
# after aligning both outputs by their line markers.  INCLUDES is a configured
# tree, for ghc/includes/config.h; it may be TREE.  OUTDIR holds the outputs.
#   bash compare.sh TREE INCLUDES OUTDIR
set -u
t=$(realpath "$1"); c=$(realpath "$2"); o=$3; here=$(dirname "$(realpath "$0")")
inc="-I$c/ghc/includes -I$t/libraries/base/include -I$t/ghc/compiler -I$t/ghc/compiler/codeGen -I$t/ghc/compiler/parser"
defs="-D__HASKELL1__=5 -D__GLASGOW_HASKELL__=602 -D__HASKELL98__ -D__CONCURRENT_HASKELL__ -DOMIT_NATIVE_CODEGEN"
cd "$t" || exit 1
n=0; same=0
for f in $(find libraries/base libraries/haskell98 ghc/compiler -path ghc/compiler/nativeGen -prune -o -path ghc/compiler/ghci -prune -o \( -name '*.hs' -o -name '*.lhs' \) -print); do
  gcc -E -undef -traditional $defs $inc -x c "$f" -o "$o/g" 2> /dev/null || continue
  clang -E -undef -traditional $defs $inc -x assembler-with-cpp "$f" -o "$o/c" 2> /dev/null || { echo "clang fails: $f"; continue; }
  n=$((n + 1))
  bash "$here/cppnorm.sh" "$f" "$o/g" | bash "$here/layoutnorm.sh" > "$o/g.l"
  bash "$here/cppnorm.sh" "$f" "$o/c" | bash "$here/layoutnorm.sh" > "$o/c.l"
  if cmp -s "$o/g.l" "$o/c.l"; then same=$((same + 1)); else
    echo "== $f"; git diff --no-index -U0 "$o/g.l" "$o/c.l" | grep '^[-+][^-+]' | cut -c1-120 | head -6
  fi
done
echo "compared $n, same layout and tokens $same"
