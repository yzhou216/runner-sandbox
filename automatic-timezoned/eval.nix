# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

/*
  Evaluates NixOS configurations of the nixpkgs tree at `nixpkgs` and
  reports, for each, the agents that geoclue accepts, whether polkit is
  on, and the derivation of the system, which forces a full evaluation.
  It also reports whether a configuration that turns polkit off still
  evaluates, and the derivation of nixosTests.geoclue2.
*/
{ nixpkgs }:
let
  lib = import "${nixpkgs}/lib";

  base = {
    nixpkgs.hostPlatform = "x86_64-linux";
    boot.loader.grub.enable = false;
    fileSystems."/" = {
      device = "/dev/vda";
      fsType = "ext4";
    };
    system.stateVersion = lib.trivial.release;
  };

  timezoned.services.automatic-timezoned.enable = true;
  gnome.services.desktopManager.gnome.enable = true;
  pantheon.services.desktopManager.pantheon.enable = true;
  noDocs.documentation.nixos.enable = false;

  eval =
    modules:
    (import "${nixpkgs}/nixos/lib/eval-config.nix" {
      system = null;
      modules = [ base ] ++ modules;
    }).config;

  info =
    modules:
    let
      config = eval modules;
      conf = config.environment.etc."geoclue/geoclue.conf".text;
    in
    {
      inherit (config.services.geoclue2) whitelistedAgents enableDemoAgent;
      whitelist = lib.findFirst (lib.hasPrefix "whitelist=") null (lib.splitString "\n" conf);
      polkit = config.security.polkit.enable;
      drvPath = config.system.build.toplevel.drvPath;
    };

  # Whether a configuration evaluates, and its value of polkit
  tryPolkit =
    modules:
    let
      r = builtins.tryEval (eval modules).security.polkit.enable;
    in
    if r.success then r.value else "error";
in
{
  configs = lib.mapAttrs (_: info) {
    timezoned = [ timezoned ];
    timezonedAgentOff = [
      timezoned
      { services.geoclue2.enableDemoAgent = false; }
    ];
    timezonedOwnList = [
      timezoned
      {
        services.geoclue2 = {
          enableDemoAgent = false;
          whitelistedAgents = [ "example-agent" ];
        };
      }
    ];
    geoclueOnly = [ { services.geoclue2.enable = true; } ];
    gnome = [ gnome ];
    gnomeTimezoned = [
      gnome
      timezoned
    ];
    pantheonTimezoned = [
      pantheon
      timezoned
    ];
    # Without the manual, whose options documentation builds from the
    # sources of nixos/ and so changes with any module
    geoclueOnlyNoDocs = [
      { services.geoclue2.enable = true; }
      noDocs
    ];
    gnomeNoDocs = [
      gnome
      noDocs
    ];
    timezonedNoDocs = [
      timezoned
      noDocs
    ];
  };

  # What a plain `security.polkit.enable = false` gives, for run.sh to show
  # the error when it does not evaluate
  polkitOffPlain =
    (eval [
      timezoned
      { security.polkit.enable = false; }
    ]).security.polkit.enable;

  polkitOff = {
    plain = tryPolkit [
      timezoned
      { security.polkit.enable = false; }
    ];
    forced = tryPolkit [
      timezoned
      { security.polkit.enable = lib.mkForce false; }
    ];
  };

  geoclue2Test =
    let
      test = (import nixpkgs { system = "x86_64-linux"; }).nixosTests.geoclue2;
    in
    {
      test = test.drvPath;
      driver = test.driver.drvPath;
    };
}
