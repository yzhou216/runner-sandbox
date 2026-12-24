# Variants of the Couperin pieces and Rameau of MutopiaProject PR 1189 at da32ec27d

Head variants of the six Couperin pieces (AspiratioMentisAdDeum,
DialogusInterJesumEtHominem, PrecatioAdDeum, SalveRegina, SalvumMeFacDeus,
UsquequoDomine) and RameauJP/lesFetesDeRamire of
<https://github.com/MutopiaProject/MutopiaProject/pull/1189>, engraved with
the build of the head and LilyPond 2.26.0, A4 and letter, in the C locale,
by the workflow and scripts of mutopia/2026-12-24-review-1189b.  Patches
are in mutopia-review-1189b-d/variants/.

- `*-novspace`: without the vspace markup command of the piece
  (common/functions.ily or common/marking-commands.ily).
- `*-nostaffsize`: without `#(set-global-staff-size 16)`.
- `*-nolayout`: without the indent, Staff minimum-Y-extent, spacing,
  margin, and line-width settings of common/common.ily.
- `ram-nominy`, `ram-nominimal`: Rameau without the Staff
  minimum-Y-extent overrides, and without ly:minimal-breaking and
  page-limit-inter-system-space.

Runs:

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51569216674>:
  the novspace, nostaffsize, and nolayout variants.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51571316407>:
  the four other Rameau variants.
