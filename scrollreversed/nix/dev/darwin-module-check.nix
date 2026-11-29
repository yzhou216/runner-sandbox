# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: GPL-3.0-or-later

# Evaluates nix-darwin systems with the module, which checks their assertions
# and options, and builds the agent and the configuration file of one of them.
{
  lib,
  pkgs,
  nix-darwin,
  module,
}:
let
  evalSystem =
    configuration:
    (import "${nix-darwin}/eval-config.nix" {
      inherit lib;
      modules = [
        module
        configuration
        {
          nixpkgs.pkgs = pkgs;
          system = {
            primaryUser = "alice";
            stateVersion = 6;
          };
        }
      ];
    }).config;

  failures =
    config:
    map (assertion: assertion.message) (lib.filter (assertion: !assertion.assertion) config.assertions);

  # Natural scrolling turned off by the user as well, as in the user's own
  # configurations, which must agree with the default of the module
  configured = evalSystem {
    services.scrollreversed = {
      enable = true;
      settings = {
        device = "trackpad";
        lines = 3;
      };
    };
    system.defaults.NSGlobalDomain."com.apple.swipescrolldirection" = false;
  };
  plain = evalSystem { services.scrollreversed.enable = true; };
  natural = evalSystem {
    services.scrollreversed.enable = true;
    system.defaults.NSGlobalDomain."com.apple.swipescrolldirection" = true;
  };
  disabled = evalSystem { };

  agent = config: config.launchd.user.agents.scrollreversed.serviceConfig;
  configFile = config: lib.elemAt (agent config).ProgramArguments 2;
  naturalScrolling = config: config.system.defaults.NSGlobalDomain."com.apple.swipescrolldirection";

  expectations = {
    "the agent keeps the label of the shipped property list" =
      (agent configured).Label == "io.yiyuzhou.scrollreversed";
    "the agent runs the package on a configuration file" =
      lib.take 2 (agent configured).ProgramArguments == [
        (lib.getExe configured.services.scrollreversed.package)
        "--config"
      ];
    "the package is installed" =
      lib.elem configured.services.scrollreversed.package configured.environment.systemPackages;
    "natural scrolling is off with the user's false" = naturalScrolling configured == false;
    "natural scrolling is off by default" = naturalScrolling plain == false;
    "natural scrolling on fails with the module's message" =
      lib.any (lib.hasInfix "services.scrollreversed.settings.device") (failures natural);
    "the enabled systems pass their assertions" = failures configured == [ ] && failures plain == [ ];
    "the disabled module adds no agent" = !(disabled.launchd.user.agents ? scrollreversed);
    "the disabled module leaves natural scrolling alone" = naturalScrolling disabled == null;
  };
  unmet = lib.attrNames (lib.filterAttrs (_: met: !met) expectations);
in
assert lib.assertMsg (unmet == [ ]) "darwin-module: unmet: ${lib.concatStringsSep "; " unmet}";
pkgs.runCommandLocal "darwin-module"
  {
    # Evaluating the whole system checks its assertions, without a build
    toplevel = builtins.unsafeDiscardStringContext configured.system.build.toplevel.drvPath;
    agents = "${configured.system.build.launchd}/user/Library/LaunchAgents";
    configured = configFile configured;
    plain = configFile plain;
  }
  ''
    echo "system: $toplevel"
    cat "$agents/io.yiyuzhou.scrollreversed.plist"
    grep -F '<string>io.yiyuzhou.scrollreversed</string>' "$agents/io.yiyuzhou.scrollreversed.plist"
    grep -F "<string>$configured</string>" "$agents/io.yiyuzhou.scrollreversed.plist"
    cat "$configured"
    grep -qx 'device = "trackpad"' "$configured"
    grep -qx 'lines = 3' "$configured"
    test "$(grep -c . "$configured")" -eq 2
    # Empty settings give a file without keys, which leaves all at their defaults
    test "$(grep -c . "$plain")" -eq 0
    touch "$out"
  ''
