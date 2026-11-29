# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

/*
  The toplevel of nixosConfigurations.router, with two build failures
  worked around, neither of which adds or removes a graphical package:
  the bcachefs module fails to build against linuxPackages_testing, so
  the default kernel replaces it, and the Modus themes of t3code fail
  with the Emacs that router uses, so the unit skips installing them.
*/
{ flakePath }:
let
  flake = builtins.getFlake flakePath;
in
(flake.nixosConfigurations.router.extendModules {
  modules = [
    (
      { lib, pkgs, ... }:
      {
        boot.kernelPackages = lib.mkForce pkgs.linuxPackages;
        systemd.user.services.t3code.serviceConfig.ExecStartPre = lib.mkForce [ ];
      }
    )
  ];
}).config.system.build.toplevel
