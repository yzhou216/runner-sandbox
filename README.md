<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# libreoffice: -Wtype-limits of OSQLParser::TokenIDToStr with Bison 3.8, before and after an int cast

Bison 3.6 and later define `YYTRANSLATE(YYX)` as
`(0 <= (YYX) && (YYX) <= YYMAXUTOK ? ... : YYSYMBOL_YYUNDEF)`.
`OSQLParser::TokenIDToStr` in `connectivity/source/parse/sqlbison.y` passes
a `sal_uInt32`, so GCC warns with `-Wtype-limits` in every build.  The patch
in `libreoffice/patches` passes `static_cast<int>(nTokenID)` instead and drops
the Coverity suppression of cid#1497933.  It applies to LibreOffice master
(0c04bb4) and to 26.8.3.1, whose `sqlbison.y` is the same.

`libreoffice/check.nix` overrides `libreoffice-unwrapped` of nixpkgs
`nixpkgs-unstable` 7687e73ff439 (LibreOffice 26.8.3.1) to build only
`Library_dbtools` and `CppunitTest_connectivity_commontools`, with
`libreoffice/TokenIDToStrDump.cxx` added to that test.  The dump test writes
`TokenIDToStr` of every token number below 4096 and of the edges of the
signed and unsigned 32-bit ranges.  `libreoffice/compare.sh` checks the
warnings and compares the dumps of the two builds.

## Results

Run 46659530856, `ubuntu-latest` with `nothing-but-nix`, Bison 3.8.2, GCC 16.2.0:

| Job | Time | sqlbison.cxx warnings | Tests |
| --- | --- | --- | --- |
| build (base) | 44 min | `sqlbison.cxx:1144:6: warning: comparison of unsigned expression in '>= 0' is always true [-Wtype-limits]` | OK (42) |
| build (patched) | 33 min | none | OK (42) |
| compare | 7 s | base warns, patched does not | dumps identical, 4102 lines |

Values above `YYMAXUTOK`, `0x7fffffff`, `0x80000000`, and `0xffffffff`
included, map to `"invalid token"` in both builds.  The warnings left in
the dbtools build come from Bison itself (`%pure-parser` deprecated in
`unoidl/source/sourceprovider-parser.y`, the conflicts of `sqlbison.y`) and
from `yynerrs` set but not used in the generated unoidl parser.
