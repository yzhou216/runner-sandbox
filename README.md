# mutopia/2026-12-24-fix-1188

Tests for MutopiaProject PR 1188
<https://github.com/MutopiaProject/MutopiaProject/pull/1188>, branch
treewide/sceaux-2.26, with LilyPond 2.26.0.  The workflow is
.github/workflows/mutopia-fix-1188.yml; the jobs, patches, and scripts
are in mutopia-fix-1188/.  Unpushed commits reach the jobs through
series.bundle on base.txt.

## Runs

- 51619590307, on 5b709b271 (the series without the removal of the
  David minimal page breaker): head jobs, all variants, convert,
  published MIDI, check, optest.  Check passes (make --keep-going check
  0 on strict-ci 4c9734611 plus the branch); MIDI 52 of 52 (David) and
  96 of 105 (Hippolyte); the Hippolyte commits job was cancelled by the
  next push.
- 51622115038, on 8fe9c4f97 (trees of the pushed head 6731ebd57): hDs,
  hDp1, hDp2, vDms2, vDpts, vDmidi, vDup0, vDpart, vDpsp, convert,
  check, and commits for both pieces including the base.  All jobs
  succeeded; check 0; the convert job reproduces both updates (30 and
  151 files) with only the listed hand edits; each commit before an
  add-file commit fails check-pieces as the base does, and the add-file
  commits build.
- 51664355453, on b17132591 (round 2 intermediate): convert reproduces
  both updates (27 and 151 files); bisect variants for the forced
  breaks, the full-size clef changes, and the grace skips.
- 51666571483 and 51668741642: bisection and combinations of the
  forced-break removals.  None of them was kept: a forced break only
  reflows the score.
- 51670616752, on c2500c4f0: superseded.
- 51701429868, on 6ee2da352 (with the removal of the David minimal
  page breaker, which the final series drops, and without the Hippolyte
  minimum-Y-extent commit):
  head jobs and all variants, convert, check, commits, published MIDI.
  Check 0; MIDI 52 of 52 and 96 of 105.
- 51704014703, on 0dd551dba: cancelled by the next push.
- 51704803226, on 660644bc7 (trees of 77412bdbf): hDs,
  hDp1, hDp2, hH, vDpt1, vDpt2, vDptr, vDms2, vDmidi, vDup0, vDpsp,
  vDxo1, vDxo2, vHmye, convert, check, commits.  Check 0; convert
  reproduces both updates (27 and 151 files); vHmye and vDptr are
  byte-identical to the head; MIDI 52 of 52 and
  96 of 105; each commit before an add-file commit fails check-pieces as
  the base does, and the add-file commits build.
- Round 10, on 77412bdbf (runs 51708837521, which printed nothing at
  the default log level, and 51709402946): vDbrk and vHbrk print, after page breaking,
  each forced break that ends or starts a system and its page
  (patches/v-dbrk.patch, v-hbrk.patch).
- Round 11, on 77412bdbf (run 51710231635): one job per forced break that starts or ends
  a system on a compressed page (round 10), with that break removed
  (patches/b-*.patch), for the count of compressed pages per PDF.
- Round 12, run 51711241272, on dee29481c (the series with the removals of the forced
  breaks of EAAprelude, FDBdavidChoeur, ACFgavotte, and EFIariette,
  whose removal lowers the count of compressed pages of a PDF in which
  they start or end a system on a compressed page): head jobs, the
  states after the first removal of each piece (vDfdb, vHefi), the
  forced breaks by page again, convert, check, commits, published.
- Round 13, run 51738795151, on dee29481c: head jobs with overrun.py (ink past the right
  margin); vDq1 (only the second break of FDBdavidChoeur line 21
  removed), vDq2 (that one and EAAprelude), vDq3 (both of
  FDBdavidChoeur); the forced-break variants of round 11 that still
  start or end a system on a compressed page (patches/c-*.patch).
- Round 14, on 5b1e2fb40 (the line 21 break of FDBdavidChoeur and the
  break of EAAprelude removed; the line 22 break kept, as its removal
  no longer lowers a count after the other two): colored heads, vDf1
  (77412bdbf with only the line 21 removal), vDeaa (EAAprelude
  restored), forced breaks by page, the FFCchoeur breaks on the new
  compressed pages (patches/e-*.patch), convert, check, commits,
  published.
- Round 14, run 51740091969: removing the forced break of FFCchoeur
  line 19 or line 44 lowers the A4 and letter counts; both end or start
  systems on compressed A4 page 119.
- Round 15, on 5b1e2fb40 with the FFCchoeur line 19 break removed (state
  G): the forced breaks on compressed pages removed one at a time on G
  (patches/f-*.patch), forced breaks by page, and crops of the ink past
  the right margin (overrun.py with OVERRUN_CROPS).
- Round 15, run 51743266343: on G, the FFCchoeur line 44 removal no
  longer lowers a count (letter 9 to 10); line 46 lowers the letter
  count but starts or ends systems only on uncompressed pages; no other
  removal lowers a count.  vGs failed twice: the registry nixpkgs had no
  cached mupdf, so engrave.sh now pins the nixpkgs of flake.lock.
- Round 16, on the final head (FDBdavidChoeur line 21, EAAprelude, and
  FFCchoeur line 19 removed): heads, convert, check, commits, published.
