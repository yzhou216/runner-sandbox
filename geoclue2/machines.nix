# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

/*
  galago and router of gitlab.com/yiyuz/flake at `flakePath`, with the
  candidate router configurations for a geoclue2 without GTK 3 added
  through extendModules, so that the flake itself stays as it is.
*/
{ flakePath }:
let
  flake = builtins.getFlake flakePath;
  inherit (flake.nixosConfigurations) galago router;

  # Router-only overlay: every geoclue2 of router, including the demo
  # agent of automatic-timezoned, without the GTK wrapper hook
  overlay =
    { ... }:
    {
      nixpkgs.overlays = [
        (final: prev: {
          geoclue2 = prev.geoclue2.override { wrapGAppsHook3 = final.wrapGAppsNoGuiHook; };
        })
      ];
    };

  # Only the module option, which leaves the agent of automatic-timezoned
  packageOption =
    { pkgs, ... }:
    {
      services.geoclue2.package = pkgs.geoclue2.override { wrapGAppsHook3 = pkgs.wrapGAppsNoGuiHook; };
    };

  # The module option, plus the agent of automatic-timezoned forced to it
  packageOptionAndAgent =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ packageOption ];
      systemd.services.automatic-timezoned-geoclue-agent.serviceConfig.ExecStart =
        lib.mkForce "${config.services.geoclue2.package}/libexec/geoclue-2.0/demos/agent";
    };

  demoAgentOff = {
    services.geoclue2 = {
      enableDemoAgent = false;
      whitelistedAgents = [ "geoclue-demo-agent" ];
    };
  };

  routers = {
    base = router;
    overlay = router.extendModules { modules = [ overlay ]; };
    overlayAgentOff = router.extendModules {
      modules = [
        overlay
        demoAgentOff
      ];
    };
    packageOption = router.extendModules { modules = [ packageOption ]; };
    packageOptionAndAgent = router.extendModules { modules = [ packageOptionAndAgent ]; };
  };

  # What each router runs of geoclue: the package of the module and the
  # unit of the agent of automatic-timezoned, which holds its ExecStart
  geoclueOf = system: {
    package = system.config.services.geoclue2.package;
    agentUnit = system.config.systemd.units."automatic-timezoned-geoclue-agent.service".unit;
  };
in
{
  drvs = {
    galago = galago.config.system.build.toplevel.drvPath;
    galagoGeoclue2 = galago.pkgs.geoclue2.drvPath;
    galagoGeoclue2WithDemoAgent = galago.pkgs.geoclue2-with-demo-agent.drvPath;
    galagoModulePackage = galago.config.services.geoclue2.package.drvPath;
    router = router.config.system.build.toplevel.drvPath;
    routerGeoclue2 = router.pkgs.geoclue2.drvPath;
    routerGeoclue2WithDemoAgent = router.pkgs.geoclue2-with-demo-agent.drvPath;
    routerModulePackage = router.config.services.geoclue2.package.drvPath;
    routerOverlay = routers.overlay.config.system.build.toplevel.drvPath;
    routerOverlayAgentOff = routers.overlayAgentOff.config.system.build.toplevel.drvPath;
    routerPackageOptionAndAgent = routers.packageOptionAndAgent.config.system.build.toplevel.drvPath;
  };

  # What galago sets for geoclue and its consumers
  galagoSettings = {
    inherit (galago.config.services.geoclue2)
      enable
      enableDemoAgent
      whitelistedAgents
      ;
    appConfig = builtins.attrNames galago.config.services.geoclue2.appConfig;
    automaticTimezoned = galago.config.services.automatic-timezoned.enable;
    localtimed = galago.config.services.localtimed.enable;
    flatpak = galago.config.services.flatpak.enable;
    portal = galago.config.xdg.portal.enable;
    gnome = galago.config.services.desktopManager.gnome.enable;
  };

  # What router sets that automatic-timezoned relies on
  routerSettings = {
    inherit (router.config.services.geoclue2) enable enableDemoAgent whitelistedAgents;
    automaticTimezoned = router.config.services.automatic-timezoned.enable;
    polkit = router.config.security.polkit.enable;
    timeZone = router.config.time.timeZone;
    t3code = router.config.services.t3code.enable;
  };
  galagoPolkit = galago.config.security.polkit.enable;

  geoclue = builtins.mapAttrs (_: geoclueOf) routers;
}
