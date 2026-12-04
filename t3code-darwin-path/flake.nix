# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Throwaway nix-darwin configuration for the runner, with the t3code package
# of t3code-package.nix, which adds passthru.runtimePackages, on the nixpkgs
# of the flake lock of yzhou216.  The workflow overrides nix-darwin with the
# module before and after it installs the runtime packages.
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/0239e8531fa85b5e6c75eb4bac462c20a9aae230";
    nix-darwin = {
      url = "github:yzhou216/nix-darwin/c85e112514205e141b7d8ae68759d07545bcf4ad";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nix-darwin, ... }:
    {
      darwinConfigurations.t3code = nix-darwin.lib.darwinSystem {
        modules = [
          (
            { pkgs, ... }:
            {
              nixpkgs.hostPlatform = "aarch64-darwin";
              nixpkgs.config.allowUnfreePredicate = p: (p.pname or "") == "claude-code";
              system = {
                primaryUser = "runner";
                stateVersion = 6;
              };
              # The runner's Nix stays as the installer left it
              nix.enable = false;
              # As on galapagos, /etc/bashrc of nix-darwin sources set-environment
              programs.bash.enable = true;
              programs.zsh.enable = false;

              services.t3code = {
                enable = true;
                package = pkgs.callPackage ./t3code-package.nix {
                  enableClaude = true;
                  enableOpencode = true;
                  t3code-unwrapped = pkgs.t3code.unwrapped;
                  t3code-resource-monitor = pkgs.t3code.resourceMonitor;
                };
              };
            }
          )
        ];
      };
    };
}
