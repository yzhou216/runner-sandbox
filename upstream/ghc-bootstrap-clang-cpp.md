<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft: ghc-bootstrap pull request for clang

Not filed.  For https://github.com/andreabedini/ghc-bootstrap, as a new
patch in `ghc622/patches/` with the content of yzhou216/nixpkgs branch
`ghc-bootstrap-503150-freebsd-fixes`
(`pkgs/development/compilers/ghc/bootstrap/6.2.2/clang-cpp.patch`, at
750b4c7a).  Nixpkgs applies it to the tarball before the chain's patches,
which still apply after it; as a chain patch it would need its line numbers
checked against the patched tree.  Stage 2 compiles the pristine tarball,
so the patch has to reach its source as well (Nixpkgs fe9619fe).  It goes
with `upstream/ghc-bootstrap-cc.md`.

## Title

Preprocess Haskell source with clang as with GNU cpp

## Body

With clang as the C compiler, as on FreeBSD and macOS, GHC 6.2.2's
preprocessing of Haskell source differs from GNU cpp's in three ways that the
6.2.2 sources depend on:

- clang takes a `#` after leading whitespace for a directive, so base stops
  at the first `  #-}` that closes a `RULES` pragma ("invalid preprocessing
  directive").
- In traditional mode clang expands a function-like macro only when the `(`
  follows its name directly, so `ASSERT (e)`, `ASSERT2 (e, msg)`, `WARN (e,
  msg)` and `FSLIT ("s")` stay in the source of eight compiler modules.
- After a macro call over several lines, or a line ending in a backslash,
  clang indents the next line by its column in bytes, which counts a tab as
  one; UniqFM.lhs line 337 then fails to parse in stage 2.

The patch makes the driver preprocess Haskell source as
`assembler-with-cpp`, as later GHCs do for clang, drops the space in the ten
macro calls, and indents the three affected lines of code (UniqFM, Simplify,
SetLevels) with spaces.  With gcc, every module but DriverPipeline.hs and
the three re-indented ones preprocesses to the same text as before, and
those three to the same layout.  With clang, base, haskell98 and the
compiler preprocess to gcc's layout and
tokens, but for comments and one line break inside an explicit `{ }` block
in `Foreign/Storable.hs`.  The comparison is in yzhou216/runner-sandbox
branch `ghc-bootstrap/2026-12-07-freebsd-sandboxed`, `cpp/compare.sh`.
