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
    # The checkPhase of Nixpkgs, except that every group of tests runs even
    # when one before failed, so that the two builds can be compared, and
    # that the release and debug runs of the DMD test suite run one after the
    # other: both write the same files into the source tree.
    checkPhase = ''
      runHook preCheck
      ninja -j$NIX_BUILD_CORES all-test-runners
      export DMD_TESTSUITE_MAKE_ARGS="-j$NIX_BUILD_CORES DMD=$DMD"
      failed=()
      CTEST_PARALLEL_LEVEL=1 ctest -V -R "dmd-testsuite" || failed+=(dmd-testsuite)
      ctest --output-on-failure -R "ldc2-unittest" || failed+=(ldc2-unittest)
      ctest -V -R "lit-tests" || failed+=(lit-tests)
      ctest -j$NIX_BUILD_CORES --output-on-failure -E "ldc2-unittest|lit-tests|dmd-testsuite" ||
        failed+=(runtime-unittests)
      if [ ''${#failed[@]} -gt 0 ]; then
        echo "failed groups: ''${failed[*]}"
        exit 1
      fi
      runHook postCheck
    '';
  };
in
{
  ldc-check = pkgs.ldc.overrideAttrs withTests;
  ldc-binary-check = chain.ldc-binary.overrideAttrs withTests;
}
