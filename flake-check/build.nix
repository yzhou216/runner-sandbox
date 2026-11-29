# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Derivations of the candidate that no flake attribute names, for lines
# @<name> of flake-check/build.
{ flakePath }:
let
  flake = builtins.getFlake flakePath;
  galago = flake.nixosConfigurations.galago;
  inherit (galago.pkgs) lib;

  # The one package of galago's environment.systemPackages at the
  # priority of lib.lowPrio whose name starts with prefix
  lowPrio =
    prefix:
    let
      found = builtins.filter (
        p: (p.meta.priority or 5) == 10 && lib.hasPrefix prefix (p.name or "")
      ) galago.config.environment.systemPackages;
    in
    assert builtins.length found == 1;
    builtins.head found;
in
{
  # The neovim without wl-clipboard that tty installs
  neovimHeadless = lowPrio "neovim-";

  # The Thunderbird of galago, which no binary cache lists
  thunderbird = galago.config.programs.thunderbird.package;
}
