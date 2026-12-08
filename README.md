<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs D compilers bootstrapped from source through GDC 11 on x86_64-linux

Chain: `gdc-bootstrap` (GCC 11.5.0, C, C++ and D, built with GCC 15) builds
`gdc` (GCC 16.2.0 with D), whose `gdmd` builds a first LDC, which builds
`ldc`, which builds `dmd`.  Nixpkgs commits are on yzhou216/nixpkgs branch
`d-bootstrap-gdc`; `d-bootstrap/target.env` names the tested commit.

Runner: ubuntu-24.04 with nothing-but-nix and install-nix-action.  One job
per attribute (`d-bootstrap-gdc-step.yml`); closures pass between jobs, and
between runs through `FROM`, as artifacts.

## Runs

- 47929004174: gdc-bootstrap with the default stdenv (GCC 16) failed.
  GCC 11 does not build as C++20, the default of GCC 16
  (`libcody/cody.hh: no matching function for call to 'S2C(const char8_t [2])'`).
- 47931524359: gdc-bootstrap with GCC 13 and with GCC 15 both succeeded;
  cancelled during gdc for the switch to GCC 15.
- 47935485172: gdc-bootstrap and hello-gdc-bootstrap succeeded; gdc failed
  linking d21 (undefined `basic_string::_M_replace_cold`).  The C++ sources of
  GCC were compiled by the default g++ 16, which comes first on PATH as the
  build-platform compiler (`depsBuildBuild`), and linked by gdc 11 against
  libstdc++ 11.
- 47966392799: gdc built with `depsBuildBuild = [ gdc-bootstrap ]`.  Still
  running at the end of the session: gdc-bootstrap and hello-gdc-bootstrap
  succeeded, gdc and everything after it pending.

## Pitfalls

- In a native build, stdenv's setup puts `depsBuildBuild` on PATH before
  stdenv.cc.  A GCC built with `overrideCC` therefore compiles with the
  default `g++` unless its build compiler is overridden too.
- GDC warns about the C-family options that cc-wrapper adds (`-idirafter`,
  fortify and format hardening), which breaks LDC's CMake, as it parses the
  stderr of the D compiler.
- libphobos links the bundled zlib, so the GCC builder must keep it for D.
