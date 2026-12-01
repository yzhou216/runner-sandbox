# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Partial build of libreoffice-unwrapped of nixpkgs at rev, with or without
# the patches in ./patches: the dbtools library, which holds the SQL parser
# that Bison generates, and CppunitTest_connectivity_commontools with
# TokenIDToStrDump added.  The output holds the logs, the generated parser,
# and the dump of OSQLParser::TokenIDToStr.
{
  rev,
  nixpkgs ? builtins.fetchTarball "https://github.com/NixOS/nixpkgs/archive/${rev}.tar.gz",
  patched ? false,
}:
let
  pkgs = import nixpkgs { };
  inherit (pkgs) lib;
in
pkgs.libreoffice-unwrapped.overrideAttrs (old: {
  pname = "libreoffice-dbtools-check";

  patches = old.patches ++ lib.optionals patched (
    lib.filter (lib.hasSuffix ".patch") (lib.filesystem.listFilesRecursive ./patches)
  );

  postPatch = old.postPatch + ''
    cp ${./TokenIDToStrDump.cxx} connectivity/qa/connectivity/commontools/TokenIDToStrDump.cxx
    printf '%s\n' '$(eval $(call gb_CppunitTest_add_exception_objects,connectivity_commontools,connectivity/qa/connectivity/commontools/TokenIDToStrDump))' \
      >> connectivity/CppunitTest_connectivity_commontools.mk
  '';

  buildPhase = ''
    runHook preBuild

    results=$NIX_BUILD_TOP/results
    mkdir -p "$results"
    bison --version | head -n 1 > "$results/bison-version.txt"
    $CXX --version | head -n 1 > "$results/cxx-version.txt"

    make -j"$NIX_BUILD_CORES" "''${makeFlags[@]}" Library_dbtools 2>&1 |
      tee "$results/dbtools.log"
    cp workdir/YaccTarget/connectivity/source/parse/sqlbison.cxx "$results/"

    export TOKENID_DUMP=$results/tokenid-dump.txt
    make -j"$NIX_BUILD_CORES" "''${makeFlags[@]}" CppunitTest_connectivity_commontools 2>&1 |
      tee "$results/commontools.log"
    cp workdir/CppunitTest/connectivity_commontools.test.log "$results/" || true

    runHook postBuild
  '';

  doCheck = false;

  installPhase = ''
    cp -r "$NIX_BUILD_TOP/results" "$out"
  '';

  dontFixup = true;
  postInstall = "";
  disallowedRequisites = [ ];
})
