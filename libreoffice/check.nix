# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Partial build of libreoffice-unwrapped of nixpkgs at rev, with or without
# the patches in ./patches, that runs ./steps.sh in place of the usual build:
# the libraries that hold the GCC warnings of the patches, the tests that use
# them, and pdfunzip.  CppunitTest_connectivity_commontools gets
# TokenIDToStrDump in addition.  The output holds the logs and the results.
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
  pname = "libreoffice-warnings-check";

  patches =
    old.patches
    ++ lib.optionals patched (
      lib.filter (lib.hasSuffix ".patch") (lib.filesystem.listFilesRecursive ./patches)
    );

  postPatch = old.postPatch + ''
    cp ${./TokenIDToStrDump.cxx} connectivity/qa/connectivity/commontools/TokenIDToStrDump.cxx
    printf '%s\n' '$(eval $(call gb_CppunitTest_add_exception_objects,connectivity_commontools,connectivity/qa/connectivity/commontools/TokenIDToStrDump))' \
      >> connectivity/CppunitTest_connectivity_commontools.mk
  '';

  buildPhase = ''
    runHook preBuild
    throwlog=${./throwlog.cxx}
    source ${./steps.sh}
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
