# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Second build of the rustup of nixpkgs at rev, with another store path, as
# after an update of nixpkgs.  The tests are skipped to save time.
{ rev }:
let
  pkgs =
    (builtins.getFlake "github:NixOS/nixpkgs/${rev}").legacyPackages.${builtins.currentSystem};
in
pkgs.rustup.overrideAttrs (old: {
  doCheck = false;
  env = old.env // {
    SANDBOX_SECOND_BUILD = "1";
  };
})
