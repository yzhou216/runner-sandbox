<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1218 (catalog-keys): review of each commit, the mutopiacomposer check, and the manual with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1218>,
d3de81b29 (master) to feb69e398, four commits:

- c1 81ae0a181 MozartWA/KV299/Mozart-Concerto: set mutopiacomposer to
  its catalog key
- c2 f6e652b39 ElgarE/there-is-sweet-music: remove the header of
  Elgar-A2
- c3 27a855c03 WadeJF/adeste: remove the duplicate mutopiacomposer field
- c4 feb69e398 build-aux: fail a piece whose mutopiacomposer key is not
  in the catalog

All jobs ran on `ubuntu-latest` with Nix and the flake of each commit
(LilyPond 2.26.0), except `macos`, on `macos-latest` (macOS 26.7.3).

## Runs

- 51537983457, workflow `mutopia-review-1218c.yml`, commit 4c559dd:
  - engrave: the three pieces and BachJS/BWV776/bach-invention-05 at
    c0 to c4, at master with the engrave-piece.sh of c4 (mcheck), and
    at c4 with point-and-click (c4pnc); `manifest.sh` hashes every
    published file and zip member and the metadata without seconds
  - compare: manifests of each commit against its parent; pixels, text,
    and metadata of every PDF of c0 against c4
  - scan: `scan.py` and `collide.py` on every page of c4pnc
  - cases: 25 scratch pieces of `cases.sh` engraved at c4; the awk
    program of the check with gawk, gawk --posix, mawk 1.3.4, BusyBox
    1.37.0, and nawk 20261106; engrave-piece.sh with an unreadable
    catalog/composers.scm
  - wholetree: engrave-piece.sh on all 2134 pieces of c4 and of mcheck
    with a lilypond and a convert-ly that do nothing (`stubs.sh`)
  - doc: `make --directory=doc update-po` and `all check` at c4;
    update-po at c3 with the Texinfo files of c4
  - macos: the awk program with the awk of macOS

## Outcome

- PDFs (A4 and letter) and MIDI of the four pieces are byte-identical at
  c0 to c4.  c1 and c3 change no published file and no metadata.  c2
  changes Elgar-A2.ly in there-is-sweet-music-lys.zip and the size of
  the source in the metadata, 18708 to 18520 bytes.
- mcheck: Mozart-Concerto, there-is-sweet-music, and adeste fail before
  LilyPond runs, on the five values "Mozart W.A." (twice), "W. A. Mozart
  (1756-1791) ", "Edward Elgar (1857-1934)", and "J. F. Wade".
- c4: the four pieces engrave, check-pieces 0, check-glyphs 0.
  Mozart-Concerto has 44 warnings (4 of them programming errors) and
  compressed pages, as at master; scan rows: Mozart-Concerto 250,
  there-is-sweet-music 174, adeste 41.
- Cases: every f-* case fails with the log line and no LilyPond run,
  every p-* case passes.  x-multiline (value on the next line) passes,
  x-scheme-comment (key in a Scheme ; comment) fails, x-string-block (%{
  in a string) passes, x-hash-catalog (#"BachJS" without composer)
  fails with "no line of this form".
- Unreadable catalog: guile exits 1, engrave-piece.sh exits 1, no
  metadata.
- All awks give the output of gawk.  The awk of macOS 26.7.3 is "awk
  version 20200816" and gives the same output.
- wholetree c4: no piece fails on a key; 12 pieces fail with "no file to
  engrave" or "no \version statement".
- doc: update-po at c4 changes nothing; all check succeeds with no
  message; update-po at c3 with the Texinfo files of c4 gives the PO
  files of c4 apart from POT-Creation-Date.
- wholetree mcheck: exactly Mozart-Concerto, there-is-sweet-music, and
  adeste fail on a key, with the same 12 other failures as c4.
