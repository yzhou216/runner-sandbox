<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of treewide/pitch (MutopiaProject#1185) at 4b6cc8e8c, engraved with LilyPond 2.26.0 and compared with the published MIDI and with the branch before the review

The review of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
rebased `treewide/pitch` on master 37e804ce2 and removed the appearance
code that fails or makes LilyPond 2.26 compress pages: the font-shape
`roman` of GiordanoG/caromioben, the `forced-distance` of
BachJS/BWV639/Ich_ruf_zu_dir2, `ragged-bottom` in VivaldiA/O8/spring and
summer, and the `page-count = 1` of La Marche des Scythes in
RoyerJNP/PremierLivre.  The session `mutopia/2026-12-14-pitch` holds the
earlier runs and the scripts, copied here into `mutopia-review-1185/`.

## Files

- `mutopia-review-1185/ftp.diff`: `git diff --binary origin/master HEAD --
  ftp` of the reviewed branch, which each job applies to the tooling of
  `collection-pages` at a4f174ed9 (#1176).  Its 144 files have the same
  blobs at a4f174ed9 and at master 37e804ce2.
- The other files of `mutopia-review-1185/` are those of the session
  `mutopia/2026-12-14-pitch`.
- `.github/workflows/mutopia-review-1185.yml`: the jobs engrave, sceaux,
  and sceaux-parts of that session, comparing with run 49538839811, the
  head of the pull request before the review; and the job experiment,
  which runs only with `[experiment]` in the commit message.

## Runners

ubuntu-latest, with Nix and LilyPond 2.26.0 from the flake of the tooling.

## Runs

- 49709742707 (1f42c1d, tree of 4b6cc8e8c): engrave passes; 27 of 27
  pieces engrave, their MIDI notes are those of run 49538839811, and 20
  have the published notes, the other 7 being the known differences.
  sceaux engraves the 3 main files with the MIDI notes of run 49538839811
  and fails at the comparison with the published MIDI, where Messiah and
  PremierLivre differ as the pull request describes.  sceaux-parts
  engraves the 21 parts and the letter score of PremierLivre, all with
  status 0, including the two keyboard parts of Messiah that failed at
  `\dpts` in run 49538839811.  La Marche des Scythes has 7 pages in A4
  and 6 in letter, without the "too few pages" and compression warnings of
  run 49707757819.
- 49709234919 (cfa021d, experiment): copies of summer without the
  overrides and `\noBreak` of summer-sonnet.ly, without the global staff
  size of summer-score.ly, and without both, each still have one
  over-full page; the unchanged copy has the two of run 49709742707.
- 49707757819 (679cf96, tree of 241abb633, without the PremierLivre
  change): the same results as 49709742707 except PremierLivre, whose La
  Marche des Scythes is compressed onto one page by 582.3 staff-spaces in
  A4 and 565.1 in letter.  The warnings of caromioben (448), Ich_ruf_zu_dir2
  (2), and spring (8) are gone; summer keeps 2 over-full pages.

## Outcome

The pull request was pushed at 4b6cc8e8c with its description updated.
The warnings left are listed in the description of the pull request.
