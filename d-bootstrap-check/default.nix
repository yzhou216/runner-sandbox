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
  compilerRt = pkgs.runCommand "ldc-compiler-rt" { } ''
    mkdir -p $out/21/lib
    ln -s ${pkgs.llvmPackages_21.compiler-rt}/lib/linux $out/21/lib/linux
  '';
  withTests = old: {
    doCheck = true;
    # The first test writes a script that runs /usr/bin/env, and the second
    # makefile sets SHELL to /bin/bash, which the build sandbox lacks.  The
    # third test runs llc from the dev output of LLVM, which has no binaries.
    postPatch = old.postPatch + ''
      substituteInPlace tests/dmd/dshell/test6952.d \
        --replace-fail '#!/usr/bin/env bash' '#!${pkgs.runtimeShell}'
      substituteInPlace runtime/druntime/test/profile/Makefile \
        --replace-fail 'SHELL=/bin/bash' 'SHELL=${pkgs.runtimeShell}'
      substituteInPlace tests/lit.site.cfg.in \
        --replace-fail "os.path.join(config.llvm_tools_dir, 'llc')" '"${pkgs.llvm_21}/bin/llc"'
    '';
    # Nixpkgs builds LDC without the compiler-rt libraries of LLVM, which the
    # PGO, XRay, fuzzer and MSan tests need.  Nixpkgs lays them out as
    # lib/linux/libclang_rt.<name>-<arch>.a, where LDC expects
    # <base>/<LLVM major>/lib/linux.
    cmakeFlags = old.cmakeFlags ++ [
      "-DLDC_INSTALL_LLVM_RUNTIME_LIBS=ON"
      "-DLDC_INSTALL_LLVM_RUNTIME_LIBS_ARCH=${pkgs.stdenv.hostPlatform.parsed.cpu.name}"
      "-DCOMPILER_RT_BASE_DIR=${compilerRt}"
      "-DCOMPILER_RT_LIBDIR_OS=linux"
    ];
    # The checkPhase of Nixpkgs, except that every group of tests runs even
    # when one before failed, so that the two builds can be compared, and
    # that the release and debug runs of the DMD test suite run one after the
    # other: both write the same files into the source tree.
    checkPhase = ''
      runHook preCheck
      # Phobos joins TZDIR with the names it lists, which needs a trailing slash
      export TZDIR="$TZDIR/"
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
