# Review of MutopiaProject pull request 1185 at 100f18c71 with LilyPond 2.26.0

Read-only review of `treewide/pitch` (100f18c71, on `treewide/other-1` at
9f79fcc0b; same patch-ids as dad657cc8..bf927fe0e).  All jobs run on
`ubuntu-latest` with LilyPond 2.26.0 from Nix.  The scripts and patches
are in `mutopia-review-1185/`.

## Runs

- 51566640032 (`mutopia-review-1185.yml`): 140 states, that is, the base,
  each of the 82 commits, and 28 variants of the head, engraved with
  `make pieces` and point-and-click links and measured for warnings,
  pages, MIDI notes, and ink contacts; `reproduce` (convert-ly and
  `nix fmt` at each update commit); `strict` (`make --keep-going check`
  on `strict-ci` 945bd2136 for the 30 pieces, `LC_ALL=C`): success.
- 51569955902 (`mutopia-review-1185-b.yml`, b1): variants pha-bar,
  sum-norb, mend-legato, mend-nonull, and one more.
- 51573032449 (b2): cancelled, replaced by b3.
- 51575199178 (b3): 14 variants in `states-b.json`.

## Outcome

Every update commit reproduces with convert-ly and ly reformat plus the
hand edits its message lists (checked locally with the pre-convert edits
applied).  `nix fmt` is clean at every commit, and the strict check
passes.

Variants of the head show appearance code that still makes contacts or
warnings and that removal or the semantic construct fixes without adding
any: `\offfm` at BWV549prelude.ly:228 (beam and fingering), `\of` at
BuxWv185.ly:44 (fingering and stem), `\ot` at BuxWv185.ly:141 (text,
tie, and staff line), `\raiseScript` at violin1-iv.ly:155 of k581 (trill
and staff line), `\slurDown` in La Bagatelle and La Zaide of
PremierLivre (slur and note head), the stem and tie macros of bwv599
(`\voiceOne` and `\voiceTwo` remove the 16 rest-collision warnings and
14 contacts, MIDI unchanged), and the `\bar ""` of Phaeton (removes the
"Loose column" programming error).  The `ragged-bottom` of summer causes
its 4 "ragged-bottom was specified" warnings.  The `\musicglyph "p"`
markup of Mendelssohn_op65_6 and the Script Y-offsets of the PremierLivre
Allemande make contacts that removal moves elsewhere.

Verdict: not ready.
