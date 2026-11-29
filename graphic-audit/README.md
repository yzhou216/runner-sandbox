<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# graphic-audit: graphical libraries in what router installs

An audit of `nixosConfigurations.router` of
<https://gitlab.com/yiyuz/flake.git> at the commit in `graphic-audit/rev`,
with `graphic-audit/flake.patch` applied when it holds a diff, for
graphical libraries that a headless machine would get.  Everything runs
on `ubuntu-latest` through `.github/workflows/graphic-audit.yml`.

- The audit job evaluates router with `eval.nix` (the definitions of
  `environment.systemPackages` with their files, selected options, every
  enable option that is true, and candidate headless variants), then
  `closures.py` reads the runtime closure of each package from the narinfo
  files of cache.nixos.org, nix-community.cachix.org and
  yzhou216.cachix.org, cross-checks it with `nix path-info -r --store`, and
  explains markers with `nix why-depends --store https://cache.nixos.org`.
  `extra.nix` checks the proposed module definitions, the macOS variants,
  and what galago sets today.
- The realise job builds router with `realise.nix`, which works around two
  build failures that add or remove nothing graphical, records the exact
  closure of the system with `nix why-depends` for each graphical library,
  and builds `experiments.nix`: environments built like system-path, to see
  which of two colliding variants wins, and the headless variants that no
  cache has.

## Runs

| Run | Outcome |
| --- | --- |
| 46244965094 | Package sets collapsed to their paths in JSON, so the audit failed; the system did not build, because the bcachefs module fails against `linuxPackages_testing` and the Modus themes of t3code fail with Emacs 31.1 |
| 46245615650 | Audit results, and the exact closure of the system with both failures worked around: 2473 paths |
| 46246572019 | Collisions: at equal priority the first package in the list keeps the file; with `lib.lowPrio` on the headless variant the full one wins.  The headless neovim, jdt-language-server and ghc have no graphical libraries; geoclue without its demo agent still has GTK 3; the t3code unit builds with emacs-git-nox |
| 46247106062 | The proposed definitions merge as intended; all macOS variants are cached except racket-minimal and opencode |
| 46287078652 | The graphic series, 445dfc1, on e018cd6: the exact closure of router is 2334 paths, down from 2473; Mesa, SDL 3, and sdl2-compat are gone, and every graphical library left traces to t3code, opencode, lilypond, ihaskell, the D-Bus library, or the xauth of the PAM services |
