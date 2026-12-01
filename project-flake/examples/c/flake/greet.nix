# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# greet for the system of the Nixpkgs whose callPackage calls this, so that
# the Nixpkgs of another system cross-builds the same package
{ lib, stdenv }:
stdenv.mkDerivation {
  name = "greet";

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../Makefile
      ../src
      ../tests
    ];
  };

  enableParallelBuilding = true;

  doCheck = true;

  installPhase = ''
    runHook preInstall
    install -D greet "$out/bin/greet"
    runHook postInstall
  '';

  meta = {
    description = "Greeting in C";
    license = with lib.licenses; [
      bsd0
      cc0
    ];
    mainProgram = "greet";
  };
}
