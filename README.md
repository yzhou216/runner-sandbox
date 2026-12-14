<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: hermetic nix build of the whole website (2,123 pieces) on one ubuntu-latest runner, before and after DejaVu, compared with the nix develop build

`.github/workflows/mutopia-nix-full-build.yml` clones yzhou216/MutopiaProject,
checks out 6ad976bd34ee4b153d84f04f5c9d76110dd3f50e (branch `build-system`),
applies the unpushed commits in `mutopia-patches/` with `git am`, and builds
`packages.default` of its flake through `mutopia-website.nix`, which also
installs `build/logs` and `build/meta`.  It uploads `catalog.json`,
`logs.tar.gz` (logs and metadata), the A4 scores of seven pieces, and the
log of `nix build`.  The reference is the `nix develop` build of branch
`mutopia/2026-12-13-build-system`, run 49174422922.

## Runs

Both on `ubuntu-latest` (image ubuntu26 20261129.15.1), 4 CPUs, 16 GB, Nix
2.36.0, nothing-but-nix v12.

| Run | Patches | Outcome |
|---|---|---|
| 49184012129 | 3: the package, with a `fonts.conf` of no fonts | Passed; `nix build` 3,694 s (`buildPhase` 1 h 1 min 22 s); `result/` 697 MiB |
| 49192166488 | 5: the LilyPond wrapper sets `FONTCONFIG_FILE` to DejaVu only; `make check-glyphs` | Passed; `nix build` 3,142 s (`buildPhase` 52 min 9 s); `result/` 795 MiB |

## Results

- Every build engraved the same 1,733 pieces and failed the same 390.
- "No glyph" warnings in engraved pieces: the reference has 9 pieces and 462
  lines (CJK and fullwidth characters in 6, U+0095 in 3), besides 11
  "Fontconfig error: No writable cache directories" lines.  Run 49184012129
  has 576 pieces and 33,178 lines: the U+01C0 bars of the Mutopia footer in
  530, Cyrillic in 9, music signs in 31, IPA in 2.  Run 49192166488 has 11
  pieces and 2,896 lines: the 9 of the reference, and
  `BuxtehudeD/MembraJesuNostri` (U+266D U+266E U+266F) and
  `PurcellH/Z135/JehovaQuamMulti` (U+266D U+266F), whose figured bass names
  the font Georgia.
- A4 PDFs against the reference: 602 differ by more than 1 KB in run
  49184012129, 20 in run 49192166488.  Of the 570 pieces that lacked
  characters in run 49184012129, 551 are now within 1 KB.  The 20 are the
  two Georgia pieces (-111 KB, -44 KB), five pieces naming fonts that the
  sandbox lacks (FreeSerif, URW Chancery L, Linux Libertine O, Century
  Schoolbook L: -49 KB to +50 KB), and 13 long pieces with no font named
  (0.06% to 0.18%).  Two catalogs of the reference itself differ by a few
  bytes in 138 pieces.
- `pdffonts` shows DejaVuSans and DejaVuSans-Bold embedded in
  `AbtF/Vocalise1`, `BachJS/BWV568/bwv-568`, `ChopinFF/O28/Chop-28-11`, and
  `GiulianiM/O51/giuliani-o51-02`, DejaVuSerifCondensed for the Cyrillic of
  `KopylovA/kopylov-gladsome-light`, and DejaVuSerif-Italic for the music
  sign of `SchubertF/D120/SchubertF-D120-TrostInThraenen`.
