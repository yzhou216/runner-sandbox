# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Throwaway nix-darwin configurations for the runner, with nix-darwin from
# the branch of nix-darwin/nix-darwin#1921, which adds services.t3code.
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:yzhou216/nix-darwin/services/t3code";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nix-darwin, ... }:
    let
      system =
        configuration:
        nix-darwin.lib.darwinSystem {
          modules = [
            {
              nixpkgs.hostPlatform = "aarch64-darwin";
              nixpkgs.config.allowUnfreePredicate = p: (p.pname or "") == "claude-code";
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
        # As the flake of yzhou216 builds the package for galago
        t3code = system (
          { pkgs, ... }:
          {
            services.t3code = {
              enable = true;
              package = pkgs.t3code.override { enableClaude = true; };
            };
          }
        );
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
      };
    };
}
