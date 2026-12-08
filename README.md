<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# gcc against clang preprocessing of GHC 6.2.2's CoreUtils.lhs and PrimOp.lhs, with and without -DDEBUG

The first comparison of `clang-cpp.patch` (yzhou216/nixpkgs branch
`ghc-bootstrap-503150-freebsd-fixes`, commit 467913785cda, see
`cpp/target.env`) skipped these two modules, because they `#include` the
`primop-*.hs-incl` tables that only the chain generates.  This session
preprocesses them with gcc 16.2.0 (`-x c`) and clang 21.1.8 (`-x
assembler-with-cpp`), both from that Nixpkgs, on `ubuntu-24.04`, and
compares the outputs, then does the same for every module the build compiles
(431), with and without `-DDEBUG`.

## Result

No difference changes how GHC parses a module, with or without `-DDEBUG`.
The chain defines `DEBUG` nowhere (`build.mk`, `stage2.nix`), so only the
first column applies to the build.

| Set | Modules | Same layout and tokens | Differ |
| --- | --- | --- | --- |
| CoreUtils.lhs, PrimOp.lhs | 2 | 2 | 0 |
| CoreUtils.lhs, PrimOp.lhs, `-DDEBUG` | 2 | 2 | 0 |
| every module | 431 | 426 | 5 (comments, one brace line break) |
| every module, `-DDEBUG` | 431 | 419 | 12, all harmless (below) |

Runs: 48058204766 (final: both full runs and the two-module runs), 48055832545
(the same without the kept outputs).  The two modules came out identical in
both runs.

### Differences without -DDEBUG (the same five as the first check)

- `Foreign/Storable.hs`: clang breaks a line inside an explicit `{ }` block
  after a multi-line macro argument, so the token stream is the same and no
  layout applies.
- `basicTypes/MkId.lhs` line 290 and `utils/UniqFM.lhs` (eight lines): the
  column of a comment line after a line ending in a backslash or a macro call
  (clang counts a tab as one column).  Comments only.
- `codeGen/ClosureInfo.lhs` lines 711 and 716: `-> --false:ASSERT (null
  arg_kinds)` is a line comment in the source; gcc expands the macro inside it
  (only with -DDEBUG, otherwise it expands to nothing), clang leaves it.
- `absCSyn/AbsCUtils.lhs` line 791: a `#define` line inside a `{- -}` comment.
  clang takes it for a directive and drops the line (and defines a macro that
  nothing uses); gcc's traditional mode ignores a `#` after whitespace.

### Additional differences with -DDEBUG

All are multi-line `ASSERT`/`ASSERT2`/`WARN` calls.  gcc joins the arguments
into one line; clang keeps the line breaks, and starts each continuation line
at the column of the call (or of the argument).  The token stream is the same
in all of them (checked with whitespace removed).  Layout only matters when a
continuation line's column is not greater than the enclosing layout block's
indentation, and in none of them it is:

| Module | Call | Continuation column | Enclosing layout indentation |
| --- | --- | --- | --- |
| `codeGen/CgCase.lhs` 377 | `ASSERT2` | 4 | 0 (top-level) |
| `codeGen/CgUpdate.lhs` 41 | `ASSERT` | 4 | 0 |
| `rename/RnExpr.lhs` 1034 | `ASSERT2` | 4 | 0 |
| `rename/RnHiFiles.lhs` 207 | `WARN` | 4 | below 4, or gcc's own line 212 would break |
| `simplCore/SetLevels.lhs` 773 | `WARN` | 21 | 4 (`where` block) |
| `simplCore/Simplify.lhs` 548 | `ASSERT2` | 8, and the next line `tick ...` moves from 8 to 1 | 0 (top-level) |
| `simplCore/Simplify.lhs` 914 | `WARN` | 20 | 8 (case alternatives) |
| `typecheck/TcClassDcl.lhs` 565 | `ASSERT` | 4 | 0 |
| `basicTypes/MkId.lhs` 288 | `ASSERT` | 18 | 4 (`where` block) |

Simplify.lhs line 551 (`tick LetFloatFromLet ...`) is the one code line that
moves, from column 8 to column 1 (the tab quirk after the `ASSERT2` call), but
it stays inside the function's top-level context (indentation 0), so no layout
token appears.  A build with `-DDEBUG` would still compile; if one ever needs
the same column, indent that line with spaces as the patch does for UniqFM.

## How

`cpp/compare-driver.sh` runs GHC's driver steps for each module as the stage 2
build does: `unlit -h <path> <path> out.hs` for `.lhs`, then
`cc -E -undef -traditional -D__HASKELL1__=5 -D__GLASGOW_HASKELL__=602
-D__HASKELL98__ -D__CONCURRENT_HASKELL__ -DOMIT_NATIVE_CODEGEN [-DDEBUG]
-I. -IcodeGen -InativeGen -Iparser -I<includes> -x c|assembler-with-cpp`, in
the module's own directory with its relative path.  The flags are the driver's
(`cRAWCPP_FLAGS = "-undef -traditional"` in the chain's `Config.hs`, checked by
the workflow; `cHaskell1Version` is 5 in `DriverState.hs`).  Both outputs go
through `cpp/cppnorm-all.sh` and `cpp/layoutnorm.sh`: every line, after the
line markers, as `file@line:column|text`, with the column of the first
non-blank at Haskell's tab stops of 8 and runs of blanks squeezed.  The
column is kept, which the lead's earlier check found necessary.  Unlike the
earlier `cppnorm.sh`, which keeps only the main file's lines, `cppnorm-all.sh`
also keeps what `#include` brings in, so PrimOp.lhs's primop tables are
compared too (1661 lines).  `.lhs` files go through unlit first, which the
first check did not do.

The source is `haskell.compiler.ghc622Bootstrap.stage2.src`, the pristine
tarball with `clang-cpp.patch`, the parsers, the primop tables (in
`ghc/compiler`, where `-I.` finds them), `Config.hs`, the Ctype fixup and the
tree's includes.  Stages 2 to 5 and the installed compiler compile that
source with a GHC driver; stage 1 compiles the `ghc-6.2.2-tree` derivation
(also built here, `nix-store -qR` of the instantiated attribute shows exactly
one, `awxdg7c29969ai5fmg24y265w01a7755-ghc-6.2.2-tree.drv`) with MicroHs, which
has its own preprocessor.  The tree's generated tables are in `prelude/`, so
the driver's `-I.` would not find them there, and its CoreUtils.lhs carries a
chain comment with `+/-/*` that gcc's preprocessor reads as an unterminated C
comment (run 48053674015, "gcc fails: unterminated comment"); neither
matters, since no C preprocessor reads the tree.

## Runs

| Run | Outcome |
| --- | --- |
| 48028050617 | tree built; the settings step failed (`tree.config` is a directory) |
| 48029940670 | the settings step failed again (`cHaskell1Version` is in `DriverState.hs`, not `Config.hs`) |
| 48053674015 | tree built; the preprocessing failed on the tree, see above |
| 48055832545 | stage 2 source: two modules, and every module with and without `-DDEBUG`, all green |
| 48058204766 | the same with the inputs and outputs of the differing modules kept (artifacts `full-nodebug`, `full-DEBUG`) |

Workflow: `.github/workflows/ghc-bootstrap-cpp-skipped-modules.yml`.
Scripts: `cpp/compare-driver.sh`, `cpp/cppnorm-all.sh`, `cpp/cppnorm.sh` and
`cpp/layoutnorm.sh` (the last two from branch
`ghc-bootstrap/2026-12-07-freebsd-sandboxed`).
