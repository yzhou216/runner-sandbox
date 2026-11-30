# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

/*
  The bcachefs-iso installer of the flake as it is, desktop included,
  with the key of the runner for root and for the nixos user, and the
  console on the serial port.  None of these changes touch the store
  or the memory of the live system.
*/
{ flake, pubKey }:
let
  installer = (builtins.getFlake flake).nixosConfigurations.bcachefs-iso.extendModules {
    modules = [
      {
        users.users.root.openssh.authorizedKeys.keys = [ pubKey ];
        users.users.nixos.openssh.authorizedKeys.keys = [ pubKey ];
        boot.kernelParams = [ "console=ttyS0,115200n8" ];
      }
    ];
  };
in
installer.config.system.build.isoImage
