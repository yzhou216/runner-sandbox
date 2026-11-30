# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: GPL-3.0-or-later

# nix-darwin module that runs scrollreversed as a launchd agent of the primary
# user, as launchd/io.yiyuzhou.scrollreversed.plist does.  The flake applies it
# to itself, so that the package defaults to its own build for the host.
{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.scrollreversed;
  naturalScrolling = config.system.defaults.NSGlobalDomain."com.apple.swipescrolldirection";
  settingsFormat = pkgs.formats.toml { };

  # Unset keys stay out of the file, which leaves them at their defaults
  configFile = settingsFormat.generate "scrollreversed.toml" (
    lib.filterAttrs (_: value: value != null) cfg.settings
  );
in
{
  options.services.scrollreversed = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      example = true;
      description = ''
        Whether to run scrollreversed as a launchd agent of
        {option}`system.primaryUser`, which reverses the scrolling of the
        devices that {option}`services.scrollreversed.settings.device`
        selects.

        Reversal is relative to the direction that System Settings gives
        every device, so the module keeps natural scrolling off through
        {option}`system.defaults.NSGlobalDomain."com.apple.swipescrolldirection"`,
        and the selected devices scroll naturally.  A configuration that turns
        natural scrolling on fails to evaluate.

        scrollreversed needs Accessibility access, which macOS grants to a
        binary by its path and code signature.  Each new store path of the
        package, as after an update of Nixpkgs or of scrollreversed, is thus a
        new program to macOS.  After a switch to one, the agent asks for
        access and waits until it is allowed under System Settings > Privacy
        & Security > Accessibility, then starts reversing without a restart
        by hand.  Entries of earlier store paths stay in that list until
        removed.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = lib.literalExpression "inputs.scrollreversed.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = ''
        scrollreversed package to run, also installed for its manual pages.
        The default comes from the scrollreversed flake, built with its own
        Nixpkgs input, or with the configuration's when that input follows
        it.
      '';
    };

    settings = lib.mkOption {
      type = lib.types.submodule {
        options = {
          device = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.enum [
                "mouse"
                "trackpad"
                "all"
              ]
            );
            default = null;
            description = ''
              Devices whose scrolling is reversed, and which therefore scroll
              naturally while the others scroll traditionally: `"mouse"`,
              which includes the Magic Mouse, `"trackpad"`, or `"all"`.
              scrollreversed defaults to `"trackpad"`, which gives a natural
              trackpad and a traditional mouse.  For both to scroll
              traditionally, disable the module.
            '';
          };

          axis = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.enum [
                "vertical"
                "horizontal"
                "both"
              ]
            );
            default = null;
            description = ''
              Axes along which scrolling is reversed: `"vertical"`,
              `"horizontal"`, or `"both"`.  scrollreversed defaults to
              `"both"`.
            '';
          };

          lines = lib.mkOption {
            type = lib.types.nullOr lib.types.ints.u8;
            default = null;
            description = ''
              Lines that each step of a mouse wheel scrolls in place of its
              accelerated distance, where 0 keeps the acceleration.  They
              apply to every scroll event in whole lines, which wheels send,
              whatever the device.  scrollreversed defaults to 0.
            '';
          };

          verbose = lib.mkOption {
            type = lib.types.nullOr lib.types.bool;
            default = null;
            description = ''
              Whether to log every scroll event and how it was classified to
              standard error, which goes to {file}`/tmp/scrollreversed.log`.
              scrollreversed defaults to false.
            '';
          };
        };
      };
      default = { };
      example = {
        device = "trackpad";
        lines = 3;
      };
      description = ''
        Configuration file of scrollreversed, which scrollreversed(5)
        describes.  Keys left `null` stay out of the file.

        The agent always reads the generated file, even an empty one, so that
        it runs on this configuration alone and a change restarts it at the
        next activation.  It ignores
        {file}`~/Library/Application Support/scrollreversed/config.toml`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # The value is only a default, so that a definition by the user takes
    # precedence.  False agrees with it, and true fails the assertion below,
    # which explains why, rather than being overridden in silence.
    system.defaults.NSGlobalDomain."com.apple.swipescrolldirection" = lib.mkDefault false;
    assertions = [
      {
        assertion = naturalScrolling == false;
        message = ''
          services.scrollreversed reverses scrolling relative to the
          traditional direction, so it needs natural scrolling off, but
          system.defaults.NSGlobalDomain."com.apple.swipescrolldirection"
          is ${builtins.toJSON naturalScrolling}.  Leave that option unset or
          set it to false, and choose the devices that scroll naturally with
          services.scrollreversed.settings.device: "trackpad" for a natural
          trackpad and a traditional mouse, "mouse" for the reverse, or "all"
          for both.
        '';
      }
    ];

    environment.systemPackages = [ cfg.package ];

    launchd.user.agents.scrollreversed = {
      serviceConfig = {
        # Label of the shipped property list, which the manual pages use and
        # which replaces an agent installed from it rather than doubling it
        Label = "io.yiyuzhou.scrollreversed";
        ProgramArguments = [
          (lib.getExe cfg.package)
          "--config"
          "${configFile}"
        ];
        LimitLoadToSessionType = "Aqua";
        ProcessType = "Interactive";
        RunAtLoad = true;
        KeepAlive = true;
        StandardErrorPath = "/tmp/scrollreversed.log";
      };
      managedBy = "services.scrollreversed.enable";
    };
  };
}
