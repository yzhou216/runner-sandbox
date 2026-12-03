# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Throwaway nix-darwin configuration for the runner: the user's
# modules/darwin/defaults.nix as it is (defaults.nix here), and the services
# of modules/darwin/graphic.nix, at the revisions of Nixpkgs and nix-darwin
# that the user's flake locks.
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/0239e8531fa85b5e6c75eb4bac462c20a9aae230";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/1722c669c27ac41528d73e4933f4bbede026f34b";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nix-darwin, ... }:
    let
      desk =
        extra:
        nix-darwin.lib.darwinSystem {
          modules = [
            ./defaults.nix
            (
              {
                config,
                lib,
                pkgs,
                ...
              }:
              {
                nixpkgs.hostPlatform = "aarch64-darwin";
                system = {
                  primaryUser = "runner";
                  stateVersion = 6;
                  # NVRAM of a virtual machine
                  startup.chime = lib.mkForce null;
                };
                # The runner's Nix and shell files stay as the installer left them
                nix.enable = false;
                programs.bash.enable = false;
                programs.zsh.enable = false;

                # As in modules/darwin/graphic.nix, with plain alacritty
                environment.systemPackages = with pkgs; [
                  alacritty
                  jankyborders
                  jq
                ];
                services = {
                  yabai.enable = true;
                  yabai.enableScriptingAddition = true;
                  skhd.enable = true;
                  sketchybar.enable = true;
                };

                # Logs for the artifacts, with skhd telling which hotkeys fire
                launchd.user.agents.yabai.serviceConfig = {
                  StandardOutPath = "/tmp/yabai.log";
                  StandardErrorPath = "/tmp/yabai.log";
                };
                launchd.user.agents.skhd.serviceConfig = {
                  ProgramArguments = lib.mkForce [
                    "${config.services.skhd.package}/bin/skhd"
                    "-V"
                  ];
                  StandardOutPath = "/tmp/skhd.log";
                  StandardErrorPath = "/tmp/skhd.log";
                };
                launchd.user.agents.sketchybar.serviceConfig = {
                  StandardOutPath = "/tmp/sketchybar.log";
                  StandardErrorPath = "/tmp/sketchybar.log";
                };
              }
            )
            extra
          ];
        };
    in
    {
      darwinConfigurations = {
        desk = desk { };
        # In case the job cannot write com.apple.universalaccess
        desk-no-universalaccess = desk (
          { lib, ... }:
          {
            system.defaults.universalaccess = {
              reduceMotion = lib.mkForce null;
              reduceTransparency = lib.mkForce null;
            };
          }
        );
      };
    };
}
