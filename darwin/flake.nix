# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Throwaway nix-darwin configurations for the runner, which import the module
# from the snapshot in scrollreversed/.  The workflow copies this directory out
# of the repository and replaces @scrollreversed@ with the snapshot's path.
{
  inputs = {
    # Another Nixpkgs than the one that scrollreversed locks, which it follows
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    scrollreversed = {
      url = "path:@scrollreversed@";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nix-darwin, scrollreversed, ... }:
    let
      system =
        configuration:
        nix-darwin.lib.darwinSystem {
          modules = [
            scrollreversed.darwinModules.default
            {
              nixpkgs.hostPlatform = "aarch64-darwin";
              system = {
                primaryUser = "runner";
                stateVersion = 6;
              };
              # The runner's Nix and shell files stay as the installer left them
              nix.enable = false;
              programs.bash.enable = false;
              programs.zsh.enable = false;
            }
            configuration
          ];
        };
    in
    {
      darwinConfigurations = {
        # The module alone, which leaves every setting to the daemon's default
        plain = system { services.scrollreversed.enable = true; };
        # Natural scrolling turned off as the user's flake does, and no device
        lines = system {
          services.scrollreversed = {
            enable = true;
            settings.lines = 3;
          };
          system.defaults.NSGlobalDomain."com.apple.swipescrolldirection" = false;
        };
        mouse = system {
          services.scrollreversed = {
            enable = true;
            settings = {
              device = "mouse";
              lines = 3;
            };
          };
        };
        # Another user agent, which keeps nix-darwin's activation of user
        # agents, and with it the removal of the module's agent
        disabled = system {
          launchd.user.agents.keep.serviceConfig = {
            ProgramArguments = [
              "/bin/sleep"
              "86400"
            ];
            RunAtLoad = true;
          };
        };

        # Each must fail to evaluate
        natural = system {
          services.scrollreversed.enable = true;
          system.defaults.NSGlobalDomain."com.apple.swipescrolldirection" = true;
        };
        misspelled = system {
          services.scrollreversed = {
            enable = true;
            settings.devices = "trackpad";
          };
        };
        too-many-lines = system {
          services.scrollreversed = {
            enable = true;
            settings.lines = 256;
          };
        };
      };
    };
}
