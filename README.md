# nixpkgs: SystemAppearance through impure host deps on aarch64-darwin with sandbox = true

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

Nix refuses a derivation with a sandbox profile, own or propagated, when
`sandbox = true`.  godot propagates a profile that only reads
`/System/Library/CoreServices/SystemAppearance.bundle`, which Nix also allows
through `__impureHostDeps` (the default `allowed-impure-host-deps` covers
`/System/Library`) in every sandbox mode.  sdl12-compat, opensurge and
pymatgen turned their Darwin tests off over "required built-in appearance
SystemAppearance not found".

`sysapp/fix.patch` converts godot to `__propagatedImpureHostDeps` and turns
those tests back on with `__impureHostDeps`.  `sysapp/build.sh` builds each
attribute from Nixpkgs master 214cb3b6bf9d with the patch, with a dummy
attribute so nothing is substituted.

## Runs

- 48765754190, `sandbox = true` on `macos-latest` (aarch64):
  - godot 4.7.2 builds (on master Nix refuses it for its profile).
  - sdl12-compat (`test/testver`) and opensurge (`--version`) get past
    SystemAppearance, then hang with "Error received in message reply
    handler: Connection invalid" until the one-hour timeout.
  - python3Packages.pymatgen does not evaluate (Python 3.14 unsupported);
    run 48807111857 on branch nixpkgs/2026-12-11-darwin-local-networking
    showed it is `disabled` for Python 3.13 too.

## Outcome

Fork branch `darwin-system-appearance` (not pushed) keeps only the godot
commit.  The tests of sdl12-compat and opensurge need more than
SystemAppearance under the sandbox, so they stay off.
