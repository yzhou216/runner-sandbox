# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Checks for the proposed split of the flake at `flakePath`: the variants
# that macOS would install, how the module system merges the proposed
# definitions of tty and graphic, and what galago sets today.
{ flakePath }:
let
  flake = builtins.getFlake flakePath;
  inherit (flake.nixosConfigurations) router galago;
  inherit (router.pkgs) lib;

  try =
    x:
    let
      r = builtins.tryEval (builtins.deepSeq x x);
    in
    if r.success then r.value else "error";

  info = p: {
    name = try p.name;
    # Not outPath, which would make toJSON print the set as that path
    out = try p.outPath;
    available = try (p.meta.available or null);
  };

  darwinOk = (builtins.tryEval flake.darwinConfigurations.iris.pkgs.hello.outPath).success;

  darwinPkgs =
    if darwinOk then
      flake.darwinConfigurations.iris.pkgs
    else
      import flake.inputs.nixpkgs {
        system = "aarch64-darwin";
        config = {
          allowUnfree = true;
          allowBroken = true;
          allowUnsupportedSystem = true;
        };
      };

  ext = modules: router.extendModules { inherit modules; };

  # Options inside attrsOf submodules have no entry in `options`
  option =
    sys: path:
    let
      o = lib.attrByPath path null sys.options;
    in
    {
      value = try (
        let
          v = lib.attrByPath path null sys.config;
        in
        if lib.isDerivation v then v.name else v
      );
      files = if lib.isOption o then try o.files else null;
    };

  ttyGraphics = {
    facter.detected.graphics.enable = lib.mkDefault false;
  };
  graphicGraphics = {
    facter.detected.graphics.enable = true;
  };
  ttyPam = {
    security.pam.services = lib.genAttrs [ "su" "su-l" ] (_: {
      forwardXAuth = lib.mkOverride 99 false;
    });
  };
  graphicPam = {
    security.pam.services = lib.genAttrs [ "su" "su-l" ] (_: {
      forwardXAuth = lib.mkOverride 98 true;
    });
  };
  ttyXdg = {
    xdg = lib.genAttrs [ "icons" "sounds" "menus" "autostart" ] (_: {
      enable = lib.mkDefault false;
    });
  };
  graphicXdg = {
    xdg = lib.genAttrs [ "icons" "sounds" "menus" "autostart" ] (_: {
      enable = true;
    });
  };
in
{
  darwin = {
    via = if darwinOk then "darwinConfigurations.iris.pkgs" else "nixpkgs";
    system = darwinPkgs.stdenv.hostPlatform.system;
    packages = lib.genAttrs [
      "ffmpeg"
      "ffmpeg-headless"
      "racket"
      "racket-minimal"
      "temurin-bin"
      "jdk21_headless"
      "jdt-language-server"
      "jdk25_headless"
      "neovim"
      "emacs-macport"
      "ihaskell"
      "opencode"
    ] (n: if darwinPkgs ? ${n} then info darwinPkgs.${n} else "missing");
  };

  merge = {
    emacsPlain = option (ext [
      ({ pkgs, ... }: { services.emacs.package = pkgs.emacs-nox; })
      ({ pkgs, ... }: { services.emacs.package = pkgs.emacs; })
    ]) [ "services" "emacs" "package" ];
    emacsDefault = option (ext [
      ({ pkgs, lib, ... }: { services.emacs.package = lib.mkDefault pkgs.emacs-nox; })
      ({ pkgs, ... }: { services.emacs.package = pkgs.emacs; })
    ]) [ "services" "emacs" "package" ];
    graphicsTty = option (ext [ ttyGraphics ]) [ "hardware" "graphics" "enable" ];
    graphicsBoth = option (ext [
      ttyGraphics
      graphicGraphics
    ]) [ "hardware" "graphics" "enable" ];
    initrdModulesTty = option (ext [ ttyGraphics ]) [ "boot" "initrd" "kernelModules" ];
    suToday = option router [ "security" "pam" "services" "su" "forwardXAuth" ];
    suLToday = option router [ "security" "pam" "services" "su-l" "forwardXAuth" ];
    suTty = option (ext [ ttyPam ]) [ "security" "pam" "services" "su" "forwardXAuth" ];
    suLTty = option (ext [ ttyPam ]) [ "security" "pam" "services" "su-l" "forwardXAuth" ];
    suBoth = option (ext [
      ttyPam
      graphicPam
    ]) [ "security" "pam" "services" "su" "forwardXAuth" ];
    iconsTty = option (ext [ ttyXdg ]) [ "xdg" "icons" "enable" ];
    iconsBoth = option (ext [
      ttyXdg
      graphicXdg
    ]) [ "xdg" "icons" "enable" ];
    timeZoneToday = option router [ "time" "timeZone" ];
  };

  galago = lib.genAttrs [
    "services.pipewire.enable"
    "services.pipewire.alsa.enable"
    "security.rtkit.enable"
    "facter.detected.bluetooth.enable"
    "facter.detected.graphics.enable"
    "hardware.bluetooth.enable"
    "hardware.graphics.enable"
    "services.emacs.package"
    "services.automatic-timezoned.enable"
  ] (n: option galago (lib.splitString "." n));
}
