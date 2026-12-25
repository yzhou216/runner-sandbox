# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Tools of the review, from the Nixpkgs revision of the flake.lock of
# MutopiaProject at 9def33279.  lilypond.nix is flake/lilypond.nix of that
# commit, so that LilyPond is the derivation that the project builds.
let
  pkgs =
    (builtins.getFlake "github:NixOS/nixpkgs/9166c1c574e359658c018c4a8a852ded7e553a18")
    .legacyPackages.x86_64-linux;
  lilypond = ((import ./lilypond.nix).perSystem { inherit pkgs; }).packages.lilypond;
in
{
  inherit lilypond;
  env = pkgs.buildEnv {
    name = "review-1188d-tools";
    paths = [
      lilypond
      pkgs.ghostscript
      (pkgs.python3.withPackages (p: [
        p.pymupdf
        p.shapely
        p.numpy
      ]))
    ];
  };
}
