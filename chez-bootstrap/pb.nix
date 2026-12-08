# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds chez from the given Nixpkgs tree, then uses that build to make the
# portable bytecode boot files that Chez Scheme ships in boot/pb.
{ nixpkgs, target ? "bootquick" }:
let
  pkgs = import nixpkgs { };
in
pkgs.chez.overrideAttrs (old: {
  pname = "chez-scheme-pb-boot-files";
  postBuild = ''
    rm -rf boot/pb
    make ${target} XM=pb
  '';
  installPhase = ''
    mkdir -p $out
    cp -r boot/pb $out/
  '';
  dontFixup = true;
  doInstallCheck = false;
})
