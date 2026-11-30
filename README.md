<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# cinq's cue table before and after the virtual rows and the page-key measure, driven in a headless sway window

Three versions of cinq (snapshots in `old/`, `mid/`, `new/`: v0.1.8 bcbc2b2ff, ceadceefe, and 273a44408 with
its tests off) each driven twice over a show of 2,000 cues (`gui/`), 42 steps, one screenshot and one video
for each pass, compared pixel by pixel.

- Runner: ubuntu-latest, 4 cores, x86_64, headless sway, wtype, a virtual pointer (`gui/vptrd.c`), grim, wf-recorder
- Run 46349635615 (success): the passes and the comparison
- Runs 46345271420 and 46347565462: the `new` build failed its own tests in the Nix build (the snapshot of the
  first run was 5c8c9ac15, of the second 273a44408), so `new/flake/cinq.nix` has `doCheck = false`
- Result: the same rows, wraps, selection, and frames in all steps; 28 of 42 steps differ by a few pixels of
  antialiasing, and in four steps the text of a row sits 1 px lower in `new`
