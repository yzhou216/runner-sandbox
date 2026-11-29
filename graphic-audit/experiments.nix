# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

/*
  Derivations that realise.sh builds after the system: environments built
  like system-path, to see which of two colliding variants wins, and the
  proposed headless variants that no cache has, to get their exact
  closures.
*/
{ flakePath }:
let
  flake = builtins.getFlake flakePath;
  router = flake.nixosConfigurations.router;
  inherit (router) pkgs;
  inherit (pkgs) lib;

  # Same arguments as system.path in nixos/modules/config/system-path.nix
  env =
    name: paths:
    pkgs.buildEnv {
      inherit name paths;
      pathsToLink = [ "/bin" ];
      ignoreCollisions = true;
    };
in
{
  ffmpegSamePrio = env "ffmpeg-same-prio" [
    pkgs.ffmpeg-headless
    pkgs.ffmpeg
  ];
  ffmpegLowPrio = env "ffmpeg-low-prio" [
    (lib.lowPrio pkgs.ffmpeg-headless)
    pkgs.ffmpeg
  ];
  racketSamePrio = env "racket-same-prio" [
    pkgs.racket-minimal
    pkgs.racket
  ];
  racketLowPrio = env "racket-low-prio" [
    (lib.lowPrio pkgs.racket-minimal)
    pkgs.racket
  ];
  javaLowPrio = env "java-low-prio" [
    (lib.lowPrio pkgs.jdk21_headless)
    pkgs.temurin-bin
  ];
  neovimLowPrio = env "neovim-low-prio" [
    (lib.lowPrio (pkgs.neovim.overrideAttrs { waylandSupport = false; }))
    pkgs.neovim
  ];

  neovimNoWayland = pkgs.neovim.overrideAttrs { waylandSupport = false; };
  jdtlsHeadless = pkgs.jdt-language-server.override { jdk25 = pkgs.jdk25_headless; };
  ghc = pkgs.haskellPackages.ghc;
  geoclueNoAgent = pkgs.geoclue2;

  # The t3code unit, whose Modus themes are built with the Emacs of the
  # system, with the emacs-git-nox of emacs-overlay as tty would have it
  t3codeUnitNox =
    (router.extendModules {
      modules = [
        (
          { lib, pkgs, ... }:
          {
            services.emacs.package = lib.mkForce pkgs.emacs-git-nox;
          }
        )
      ];
    }).config.systemd.user.units."t3code.service".unit;
}
