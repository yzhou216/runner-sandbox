# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Throwaway nix-darwin configurations for the runner, with yabai and skhd as
# the user's flake sets them up (modules/darwin/graphic.nix), at the same
# revisions of Nixpkgs and nix-darwin that it locks.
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
      system =
        configuration:
        nix-darwin.lib.darwinSystem {
          modules = [
            (
              { config, lib, ... }:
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

                # As in the user's flake
                services.yabai = {
                  enable = true;
                  enableScriptingAddition = true;
                };
                services.skhd.enable = true;
                system.defaults.dock.mru-spaces = false;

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
              }
            )
            configuration
          ];
        };

      # The fix: Switch to Desktop 1 to 6 of macOS, symbolic hot keys 118 to
      # 123, bound to cmd+1 to cmd+6, as the character, the virtual key code,
      # and the modifier mask of cmd
      desktopShortcuts.system.defaults.CustomUserPreferences."com.apple.symbolichotkeys".AppleSymbolicHotKeys =
        builtins.listToAttrs (
          builtins.genList (i: {
            name = toString (118 + i);
            value = {
              enabled = true;
              value = {
                parameters = [
                  (49 + i)
                  (builtins.elemAt [ 18 19 20 21 23 22 ] i)
                  1048576
                ];
                type = "standard";
              };
            };
          }) 6
        );

      # The fix, and settings applied at once instead of at the next login
      applySettings =
        { config, ... }:
        {
          system.activationScripts.postActivation.text = ''
            echo "applying the keyboard shortcuts..." >&2
            launchctl asuser "$(id -u -- ${config.system.primaryUser})" \
              sudo --user=${config.system.primaryUser} -- \
              /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
          '';
        };
    in
    {
      darwinConfigurations = {
        before = system { };
        after = system desktopShortcuts;
        after-activate = system {
          imports = [
            desktopShortcuts
            applySettings
          ];
        };
      };
    };
}
