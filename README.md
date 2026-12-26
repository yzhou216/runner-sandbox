<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject #1183 at 0244431b43: engravings, ink contacts, gaps, MIDI, and variants

Review 1183r of <https://github.com/MutopiaProject/MutopiaProject/pull/1183>
(branch `treewide/entries`, head 0244431b43b269b67ef49490ef1161d2d8d76aee):
MozartWA/KV130/k130, HandelGF/hallelujah, HaydnFJ/O76/op76-n1 to op76-n6,
and VivaldiA/O3/vivaldi-o3, engraved with LilyPond 2.26.0 from the
repository's flake on `ubuntu-latest`, A4 and letter, by
`build-aux/engrave-piece.sh` with point-and-click links (the plain build of
hallelujah and op76-n4 renders the same pages).

Files:

- `review-1183r/engrave.sh`: engraves one piece at a commit, with an
  optional patch.
- `review-1183r/measure.py`: ink contacts from the vector outlines of each
  PDF page (glyph outlines from the embedded fonts, paths flattened to
  1e-5 pt, near misses under 0.01 pt measured again at 1e-7 pt), the gaps
  between staves and systems, ink right of the staves and past the paper.
- `review-1183r/midicmp.py`: MIDI notes (pitch, onset, length) against the
  published files.
- `review-1183r/lyrics.sh` and `review-1183r/dump-events.ily`: music events
  of hallelujah at the head and at the base 1b772e632.
- `review-1183r/jobs.json`: the jobs of the last run; `review-1183r/var/`:
  the patches of the variants.

Runs of `.github/workflows/mutopia-review-1183r.yml`:

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51864165056>:
  cancelled (a later push).
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51864290231>:
  engraving of the nine pieces at the head, published files, MIDI
  comparison; all engravings succeeded; the hallelujah job failed in its
  lyric step, run again below.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51865605119>:
  cancelled (a later push).
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51865666418>:
  hallelujah again with the lyric events, and the measurements of every PDF
  of the head (226 files, 1615 pages, no errors); success.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51871650766>:
  cancelled before it started (a later push).
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51872230140>:
  25 variants of the head (each patch in `review-1183r/var/`), engraved and
  measured for the files they affect; 62 jobs, all succeeded, no
  measurement errors.  Outcome, against the head:
  - `\italic` removed from the texts on bar lines (k130-it, n1-it, n2-it,
    n4-it, n6-it, n2-it68, n2-it69) and `^` or `_` replaced by `-`
    (k130-dir, n2-dir65, n2-dir68, n2-dir69): every text still touches the
    same bar lines; only the number of touching glyphs changes (op76-n2
    16 to 14 in n2-it and in n2-it68, op76-n4 12 to 13, op76-n6 5 to 6);
    no page changes.
  - n6-bang, without the `!` of `iv-violin1.ily:56` and `i-viola.ily:205`
    of op76-n6: the accidentals still print and their 5 contacts with
    slurs stay; no page changes.
  - n1-tn, n3-tn, n4-tn, without every `\tupletNum`: the tuplet-number
    contacts on staff lines drop by 4, 72, and 16; no page changes.
  - Breaks: k130-brk (letter `k130-violin1` keeps 1 compressed page,
    letter `k130.pdf` 0 to 1, and 62 to 60 pages), n1-v2pb and n1-v2nb
    (op76-n1 `violin2` 2 to 2 in each paper size), n1-v2bb (2 to 4),
    n3-b1, n3-b2, n3-b4 (op76-n3 letter `score` 1 to 1, A4 0 to 0): no
    removal lowers the number of compressed pages of a file.
  - Staff sizes: n1-sz (op76-n1 `violin2` 2 to 2), n3-sz (op76-n3 `score`
    A4 0 to 15, letter 1 to 2), n6-sz (op76-n6 `score` A4 1 to 10, letter
    0 to 2): none lowers the count.

Outcome at the head (runs 51864290231 and 51865666418): no errors; the
warnings, compressed pages, over-full pages, ink past the paper, page
counts, and MIDI differences agree with the description of the pull
request.  Ink contacts per piece, kind, file, and page agree with its list
except for the clef modifier "8" of the hallelujah tenor on its G clef (136
contacts, not listed), the grace slurs of op76-n2 `i-violin1.ily:74` and
`:109` on the stems of their main notes (listed once in `violin1` page 2,
not in the 6 other places), and the source labels of tuplet numbers and two
dynamics.
