<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft: ghc-bootstrap pull request

Not filed.  For https://github.com/andreabedini/ghc-bootstrap, as a pull
request with the patch of yzhou216/nixpkgs branch
`ghc-bootstrap-503150-freebsd-fixes`
(`pkgs/development/compilers/ghc/bootstrap/ghc-bootstrap-cc.patch`), which
applies to 436cc10129a2, the commit Nixpkgs pins.  `build/mk/gen-deps.py`
runs `gcc` the same way and would need the same change; Nixpkgs does not use
it.

## Title

Run the C compiler as cc in base-order.py and Config.hs

## Body

`ghc622/tools/base-order.py` runs `gcc -E` to find the imports of
`libraries/base`, and `ghc622/gen/config-hs.mk` sets `WhatGccIsCalled =
gcc`, which becomes `cGCC` in `main/Config.hs`, the C compiler and
preprocessor of the stage 1 to 5 compilers.  On a system whose C compiler is
clang with no `gcc`, such as FreeBSD, base fails at once:

```
FileNotFoundError: [Errno 2] No such file or directory: 'gcc'
```

`cc` is the traditional name of the C compiler, which every system the chain
targets has; on GNU/Linux it is gcc as before.  clang accepts the flags
the chain passes (`-E -undef -traditional -x c -P`).
