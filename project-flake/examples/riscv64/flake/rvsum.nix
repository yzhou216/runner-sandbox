# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# rvsum for the system of the Nixpkgs whose callPackage calls this, which
# must be riscv64 GNU/Linux, since rvsum holds RISC-V instructions
{ lib, stdenv }:
stdenv.mkDerivation {
  name = "rvsum";

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../Makefile
      ../src
      ../tests
    ];
  };

  enableParallelBuilding = true;

  installPhase = ''
    runHook preInstall
    install -D rvsum "$out/bin/rvsum"
    runHook postInstall
  '';

  meta = {
    description = "Sum of integers, added by RISC-V instructions";
    license = with lib.licenses; [
      bsd0
      cc0
    ];
    mainProgram = "rvsum";
    platforms = [ "riscv64-linux" ];
  };
}
