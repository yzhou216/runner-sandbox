# Mutopia VivaldiA/O8/winter: pull request 1085 rebased on master and updated to LilyPond 2.26.0 engraves with the same MIDI

The job builds the piece with `piece build`, as CI does, from the flake at
the tip of piece-tools (131699ccc).

Run 49569354249 on ubuntu-latest, with the piece as master has it and as
`pull/1085/head` has it:
<https://github.com/yzhou216/runner-sandbox/actions/runs/49569354249>

- master: fails.  `winter3*.ly` call `override-auto-beam-setting`, which
  LilyPond 2.26 no longer defines, and `winter3c.ly` has syntax errors
  (unexpected MUSIC_IDENTIFIER).
- pull request 1085: succeeds and writes the score, the five parts, and
  three MIDI files.  It declares 2.24.3.  13 warnings: 4 for
  `tupletSpannerDuration`, set as a moment where 2.26 takes a rational, and
  the rest for page compression.

Run 49576915668 on ubuntu-latest, with `mutopia-winter-1085/winter-2.26.patch`
(pull request 1085 merged into master with both sides formatted by
`nix fmt`, master's license field, convert-ly to 2.26.0, and the translated
beaming lines removed):
<https://github.com/yzhou216/runner-sandbox/actions/runs/49576915668>

- succeeds.  The three MIDI files are byte for byte the same as those of
  pull request 1085 in run 49569354249.  8 warnings, all for page
  compression.  The score has 21 pages, the solo part 6, the other parts
  3 or 4.

Run 49577994673 on ubuntu-latest, with the tagline of `winter-header.ly`
changed from CC BY-SA 3.0 to CC BY-SA 4.0:
<https://github.com/yzhou216/runner-sandbox/actions/runs/49577994673>

- succeeds.  The MIDI files are again byte for byte the same as those of
  pull request 1085, and the last page of the score names the CC BY-SA 4.0
  International License with a link to by-sa/4.0.

Run 49605965527 on ubuntu-latest, with the corrections from an audit of
every part against the first edition (Le Cène, 1725):
<https://github.com/yzhou216/runner-sandbox/actions/runs/49605965527>

- succeeds, with the same 8 page compression warnings.  Against run
  49577994673 the MIDI notes differ only where intended: 9 notes of
  movement 1, bar 48 (violino secondo and solo) and 3 of movement 3,
  bar 70 (violino primo) a semitone higher, and 3 new bass notes in
  movement 3, bars 86 to 88, where the ties were removed.

Run 49626934412 on ubuntu-latest, with the solo tremolos of movement 1,
bars 48 to 55, written as the plain notes of the first edition, and the
tagline back at CC BY-SA 3.0 (left for a treewide change):
<https://github.com/yzhou216/runner-sandbox/actions/runs/49626934412>

- succeeds, with the same 8 page compression warnings.  The three MIDI
  files are byte for byte the same as those of run 49605965527.

Run 49629446539 on ubuntu-latest, five variants that each remove some
layout code before the build (`mutopia-winter-1085/variants/`), with
lilypond run on each file to name the file of a warning:
<https://github.com/yzhou216/runner-sandbox/actions/runs/49629446539>

| Variant | Warnings | Score pages |
| --- | ---: | ---: |
| base | 8, all in the score | 21 |
| no-ragged, `\paper { ragged-bottom = ##t }` removed | 0 | 21 |
| no-staffsize, `set-global-staff-size 18` removed | 4 | 25 |
| sonnet, layout code of the sonnet voices removed | 8 | 21 |
| all of the above, `\noBreak` and spacing overrides removed | 2 | 25 |

The MIDI files of no-ragged are byte for byte those of base.  Pull
request 1192 removes `ragged-bottom` in its own commit.
