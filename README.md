<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: hermetic nix build of the whole website (2,123 pieces) on one ubuntu-latest runner, three font configurations compared with the nix develop build

`.github/workflows/mutopia-nix-full-build.yml` clones yzhou216/MutopiaProject
at `BASE_SHA` and builds `packages.default` of its flake through
`mutopia-website.nix`, which also installs `build/logs` and `build/meta`.  It
uploads `catalog.json`, `logs.tar.gz` (logs and metadata), the A4 scores of a
few pieces, and the log of `nix build`.  The first two runs applied unpushed
commits from `mutopia-patches/` with `git am` on top of
6ad976bd34ee4b153d84f04f5c9d76110dd3f50e; the third builds the pushed
ea209cd314a0fa126186bb5c26a6d089c41a2540 (branch `build-system`).  The
reference is the `nix develop` build of branch
`mutopia/2026-12-13-build-system`, run 49174422922.

## Runs

All on `ubuntu-latest` (image ubuntu26 20261129.15.1), 4 CPUs, 16 GB, Nix
2.36.0, nothing-but-nix v12.

| Run | Fonts of LilyPond | Outcome |
|---|---|---|
| 49184012129 | `fonts.conf` of no fonts in `preBuild` | Passed; `nix build` 3,694 s (`buildPhase` 1 h 1 min 22 s); `result/` 697 MiB |
| 49192166488 | wrapper sets `FONTCONFIG_FILE` to DejaVu only | Passed; `nix build` 3,142 s (`buildPhase` 52 min 9 s); `result/` 795 MiB |
| 49220249922 | wrapper adds the rules of fontconfig's `conf.d` but `50-user.conf` and `51-local.conf` | Passed; `nix build` 3,037 s (`buildPhase` 50 min 24 s); `result/` 795 MiB |

## Results

- Every build engraved the same 1,733 pieces and failed the same 390.
- "No glyph" warnings in engraved pieces: the reference has 9 pieces and 462
  lines (CJK and fullwidth characters in 6, U+0095 in 3), besides 11
  "Fontconfig error: No writable cache directories" lines.  Run 49184012129
  has 576 pieces and 33,178 lines (the U+01C0 bars of the Mutopia footer in
  530, Cyrillic in 9, music signs in 31, IPA in 2).  Run 49192166488 has 11
  pieces and 2,896 lines: the 9 of the reference, and the flat, natural, and
  sharp signs of `BuxtehudeD/MembraJesuNostri` and
  `PurcellH/Z135/JehovaQuamMulti`, whose figured bass names Georgia.  Run
  49220249922 has exactly the 9 pieces and 462 lines of the reference.
- A4 PDFs differing from the reference by more than 1 KB: 602, 20, and 13 in
  the three runs.  Of the 20 of run 49192166488, the 7 that name fonts are
  within 553 bytes in run 49220249922.  The 13 left are multi-score zips
  (1,143 to 7,327 bytes, at most 0.18%), unchanged from run 49192166488:
  each PDF embeds the same fonts as the reference, but the DejaVu subsets of
  nixpkgs' `dejavu_fonts` are a few dozen bytes shorter than Ubuntu's, 83
  bytes per PDF in `MozartWA/KV229/divertimento`.  Two catalogs of the
  reference itself differ by a few bytes in 138 pieces.
- `pdffonts` in run 49220249922: DejaVuSerif, -Bold, and -Italic in the two
  Georgia pieces; DejaVuSans and DejaVuSans-Bold in `AbtF/Vocalise1`,
  `BachJS/BWV248/Bach_BrichAn`, `BachJS/BWV568/bwv-568`,
  `ChopinFF/O28/Chop-28-11`, and `GiulianiM/O51/giuliani-o51-02`;
  DejaVuSerifCondensed for the Cyrillic of
  `KopylovA/kopylov-gladsome-light`.
