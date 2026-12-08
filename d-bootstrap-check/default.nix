# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# The test suite of LDC built from GDC and of LDC built from the binary
# release, with the tests fixed that cannot pass in the build sandbox.  These
# fixes stay here, as Nixpkgs does not run the tests of LDC.
{ nixpkgs }:

let
  pkgs = import nixpkgs { };
  chain = import ../d-bootstrap { inherit nixpkgs; };
  withTests = old: {
    doCheck = true;
    # This test writes a script that runs /usr/bin/env, which the build
    # sandbox lacks
    postPatch = old.postPatch + ''
      substituteInPlace tests/dmd/dshell/test6952.d \
        --replace-fail '#!/usr/bin/env bash' '#!${pkgs.runtimeShell}'
    '';
  };
in
{
  ldc-check = pkgs.ldc.overrideAttrs withTests;
  ldc-binary-check = chain.ldc-binary.overrideAttrs withTests;
}
