<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: hermetic nix build of the whole website (2,123 pieces) on one ubuntu-latest runner, compared with the nix develop build

`.github/workflows/mutopia-nix-full-build.yml` clones yzhou216/MutopiaProject,
checks out 6ad976bd34ee4b153d84f04f5c9d76110dd3f50e (branch `build-system`),
applies the three unpushed commits in `mutopia-patches/` with `git am`, and
builds `packages.default` of its flake through `mutopia-website.nix`, which
also installs `build/logs` and `build/meta`.  It uploads `catalog.json`,
`logs.tar.gz` (logs and metadata), and the log of `nix build`.

## Run

| Run | Runner | Outcome |
|---|---|---|
| 49184012129 | `ubuntu-latest` (image ubuntu26 20261129.15.1), 4 CPUs, 16 GB, Nix 2.36.0, nothing-but-nix v12 | Passed; `nix build` took 3,694 s, of which `buildPhase` 1 h 1 min 22 s; `result/` 697 MiB with logs |

## Results

- 1,733 of 2,123 pieces engraved and 390 failed, exactly the same pieces as
  the `nix develop` build of branch `mutopia/2026-12-13-build-system` (run
  49174422922).  The metadata of the pieces engraved in both is identical.
- The sandbox has no fonts but those of LilyPond and TeX Gyre.  LilyPond in
  `nix develop` on Ubuntu read `/etc/fonts/fonts.conf` and fell back to
  DejaVu in `/usr/share/fonts`.  570 engraved pieces get "no glyph"
  warnings only in the sandbox: the U+01C0 bars of the Mutopia copyright
  footer in 530, music signs U+2669 to U+266F in 31, Cyrillic lyrics in 9,
  IPA letters in 2, and 3 others.  `DejaVu Sans`, which 257 pieces name,
  silently becomes TeX Gyre Heros or Schola.
- 685 A4 PDFs differ in size: 570 with those warnings (smaller by a median
  of 86 KB), 30 more that name DejaVu, `SardainL/petitefille` (URW Chancery
  L), `ChopinFF/O27/chopin-nocturne-8` (a flat sign in its title), and 83
  by under 15 bytes.
- The 11 "Fontconfig error: No writable cache directories" messages of the
  earlier build are gone.  Beyond fonts, logs differ only in page
  compression warnings of a few pieces, from the changed text widths;
  nothing points to HOME, missing files, network, locale, or tools.
