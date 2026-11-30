# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

/*
  The installation-cd-minimal-new-kernel-no-zfs installer of Nixpkgs at
  REV, with Lix as nix.package when IMPL is "lix" and the default Nix
  otherwise.  The additions are the key of the runner, the serial
  console, and git, jq, and disko for the reproduction of the
  disko-install failure.
*/
{
  rev,
  impl,
  pubKey,
}:
let
  nixpkgs = builtins.fetchTarball "https://github.com/NixOS/nixpkgs/archive/${rev}.tar.gz";
  installer = import "${nixpkgs}/nixos/lib/eval-config.nix" {
    system = "x86_64-linux";
    modules = [
      "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal-new-kernel-no-zfs.nix"
      (
        { lib, pkgs, ... }:
        {
          nix.package = lib.mkIf (impl == "lix") pkgs.lix;
          users.users.root.openssh.authorizedKeys.keys = [ pubKey ];
          users.users.nixos.openssh.authorizedKeys.keys = [ pubKey ];
          boot.kernelParams = [ "console=ttyS0,115200n8" ];
          environment.systemPackages = [
            pkgs.disko
            pkgs.git
            pkgs.jq
          ];
        }
      )
    ];
  };
in
installer.config.system.build.isoImage
