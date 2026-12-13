# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Packages to build from one Nixpkgs source.  npm builds record the arguments
# of every npm call in $out/nix-support/npm-args through a shell function.
{ nixpkgs }:
let
  pkgs = import nixpkgs { config.allowUnfree = true; };
  npmArgs =
    drv:
    drv.overrideAttrs (old: {
      preConfigure = ''
        npm() {
          printf 'npm' >> "$NIX_BUILD_TOP/npm-args"
          printf ' %q' "$@" >> "$NIX_BUILD_TOP/npm-args"
          printf '\n' >> "$NIX_BUILD_TOP/npm-args"
          command npm "$@"
        }
      ''
      + (old.preConfigure or "");
      postFixup = (old.postFixup or "") + ''
        mkdir -p "$out/nix-support"
        cp "$NIX_BUILD_TOP/npm-args" "$out/nix-support/npm-args"
      '';
    });
in
{
  inherit (pkgs)
    yt-dlp
    gorm
    spellchecker-cli
    smithy-cli
    treecat
    ;
  # Prints what go sees, then builds the bundle as usual
  k3s-bundle = pkgs.k3s.passthru.k3sBundle.overrideAttrs (old: {
    preBuild = ''
      echo "GO-CGO_CFLAGS: $(go env CGO_CFLAGS)"
    ''
    + (old.preBuild or "");
  });
  ghui = npmArgs pkgs.ghui;
  css-variables-language-server = npmArgs pkgs.css-variables-language-server;
  octave-statistics = pkgs.octavePackages.statistics;
  tcl-expect = pkgs.tclPackages.expect;
  sbcl-alexandria = pkgs.sbclPackages.alexandria;
}
