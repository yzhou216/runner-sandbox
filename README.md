<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# libreoffice: a series for the three GCC 16 warnings of LibreOffice's own code, built and tested before and after

The Hydra build of `libreoffice-unwrapped` (nixpkgs-unstable 7687e73ff439,
LibreOffice 26.8.3.1, GCC 16.2.0, build 355814899) shows three compiler
warnings outside `workdir/UnpackedTarball`.  The series in
`libreoffice/patches`, on LibreOffice master fe2b90ec4b and also clean on
26.8.3.1, fixes them:

1. `connectivity: avoid -Wtype-limits in OSQLParser::TokenIDToStr`: pass
   `static_cast<int>(nTokenID)` to `YYTRANSLATE`, which tests `0 <= YYX`
   since Bison 3.6.
2. `unoidl: silence -Wunused-but-set-variable for yynerrs`: Bison's pure
   `yyparse` only increments its local `yynerrs`; a `push`/`ignored` pragma
   at the end of the prologue and a `pop` at the start of the epilogue cover
   the generated parser only.
3. `sdext: throw parser_error directly in PDFGrammar::parseError`: `throw_`
   is `[[noreturn]]` only in LibreOffice's bundled Boost
   (`external/boost/boost.spirit.noreturn.patch`), not in a system Boost.

`libreoffice/check.nix` overrides `libreoffice-unwrapped` to run
`libreoffice/steps.sh` instead of the full build: one make per goal for
`Library_dbtools`, `Library_unoidl`, `Executable_unoidl-write`,
`Library_pdfimport`, and `Executable_pdfunzip`, then
`CustomTarget_unoidl/unoidl-write_test`,
`CppunitTest_connectivity_commontools` with `TokenIDToStrDump.cxx` added,
`CppunitTest_sdext_pdfimport`, and pdfunzip on the PDFs of `sdext/qa` and on
eight broken ones, under `throwlog.cxx`, an `LD_PRELOAD` shim that logs each
C++ throw.  `libreoffice/compare.sh` compares the two builds.

## Results

Run 46810486673, `ubuntu-latest` with `nothing-but-nix`, Bison 3.8.2, GCC
16.2.0, 68 minutes for base and 37 for patched:

| Check | Base | Patched |
| --- | --- | --- |
| Compiler warnings in all step logs | the three | none |
| Every step | exit 0 | exit 0 |
| unoidl-write_test | passes | passes |
| CppunitTest_connectivity_commontools | OK (42) | OK (42) |
| CppunitTest_sdext_pdfimport | OK (13) | OK (13) |
| `udkapi`, `offapi`, `oovbaapi`, `cppuhelper` rdbs | | same SHA-256 |
| TokenIDToStr dump, 4102 lines | | identical |
| pdfunzip on 15 PDFs: exit codes, output files, stdout | | identical |
| Throws while pdfunzip ran | 2 `boost::wrapexcept<parser_error<...>>` | 2 `parser_error<...>` |

`broken-dict-end.pdf` and `broken-array-end.pdf` reach `parseError` and
`PDFReader::read` catches the error in both builds.

Earlier runs: 46659530856 (branch `libreoffice/2026-12-01-type-limits`, the
first patch alone), 46789804275 and 46791478529 (this branch; a `find` on a
missing directory stopped the first, and several make goals in one call
raced on unpacking libeot in the second).
