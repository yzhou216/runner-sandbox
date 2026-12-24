<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1189 at da32ec27d: causes of the head problems of the 7 organ pieces

Subreview (letter a) of the head-first review on branch
mutopia/2026-12-24-review-1189b, for bwv542, bwv582, bwv652, bwv654,
bwv660, bwv682, and bwv769.  Every variant is a patch on the head
da32ec27d that engraves the landscape pages as "a4landscape" and
"letterlandscape" (unrotated music, so that the contact scan works) and,
except for the `-land` states, removes or replaces one kind of appearance
code.  Workflow: .github/workflows/mutopia-review-1189b-a-var.yml;
variants and patches: mutopia-review-1189b-a/variants.json and
mutopia-review-1189b-a/variants/.

Runs, all with LilyPond 2.26.0 and the build of the head, LC_ALL=C:

- 51568519367: the 7 `-land` baselines.
- 51570911512: 38 cause variants (nohals, voices, noshift, notieoff,
  nostemlen, nomm, nobreak, noscript, noslash, notuppad, triolen, beam,
  ssp, tsdown, notsoff, nostemoff, notie).
- 51575523541: 8 narrower variants (bwv542-h82, -h987, -notiedir,
  bwv582-s233, -notiedir, bwv769-s727, -h551, -h494).
- 51576786448: bwv652-voices, bwv654-voices.

Outcome: replacing `\halsup`/`\halsdown`/`\stemUp`/`\stemDown` with
`\voiceOne`/`\voiceTwo` removes all rest-collision warnings of bwv652 and
bwv654 and nearly all of bwv542 (216 to 6), bwv582 (276 to 10), and
bwv769 (176 to 4).  The ports of set-script-property (ssp) change no
contact; the port of the bwv582 auto-beam settings (triolen) removes the
two beam-slope warnings and 6 contacts at bars 140 to 144.
