<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1220 at 250796c1d with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1220>,
branch remaining-failures at 250796c1dda3ff75822683843c69a4cc5ff4e50d on
catalog-keys at fa407b2bc00bc15051f7f184d9fc1e8c99d2bcc7, 8 commits.  All
jobs run on ubuntu-latest (GNU/Linux amd64) in the Nix dev shell of the
project, with LilyPond 2.26.0.  The scripts are in `mutopia-review-1220/`;
geom.py, measure.py, compare.py, crops.py, crops-all.sh, wrap.sh,
reproduce.sh, and fmtcheck.sh come from mutopia/2026-12-24-review-1186.

## Runs

- 51530056265
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51530056265>:
  each commit and its parent, A4 and letter, with the catalog checks, the
  variants of `states-1.json`, the reproduction of both updates with
  convert-ly and nix fmt, nix fmt at each commit, and the MIDI against the
  old site.  The crops step failed on a bad nix shell argument; everything
  before it succeeded.
- 51531992620
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51531992620>:
  rialto_ripples and autumn at head and without, or with voice settings in
  place of, their stem directions, and autumn without the single-note beam
  of autumn3.ly:270, with crops.  Success.
- 51533391803
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51533391803>:
  autumn with `\voiceOne` and `\voiceTwo` only at autumn3.ly:133 and 146,
  and the MIDI programs of REMIX_AE_I with #1185.  Success.

## Outcome

Not ready.  Both updates reproduce and keep every MIDI pitch of the old
site.  `f8[]` at autumn3.ly:270 makes a beam touch a bar line on letter
paper, and `\stemDown` and `\stemUp` at autumn3.ly:133 and 146 let a tie
touch the tremolo strokes in bars 62, 64, and 66 of the third movement;
`\voiceTwo` in place of the `\stemDown` at rialto_ripples-music.ly:423
removes the one warning of rialto_ripples.  The description lists none of
the contacts at head.
