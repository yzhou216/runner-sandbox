# mutopia/2026-12-24-review-1188b

Review of MutopiaProject PR 1188
<https://github.com/MutopiaProject/MutopiaProject/pull/1188>, branch
treewide/sceaux-2.26, head 6731ebd57 (not restacked), with LilyPond
2.26.0.  The workflow is .github/workflows/mutopia-review-1188b.yml;
jobs, patches, and scripts are in mutopia-review-1188b/ (scripts taken
from mutopia/2026-12-24-fix-1188).  Round 3 ran on the sibling branch
mutopia/2026-12-24-review-1188b-r3 so as not to cancel round 2.

## Runs

- 51661739135: head (hDs, hDp1, hDp2, hH), every variant cited by the
  commit messages, and vDpad, vDxo, vDsax, vDfsc, vHefi, vHmye, vHstem,
  vHfsc; check 0.  commits and convert failed on a shallow clone.
- 51664437854: commits and convert with full history.  Every commit
  before an add-file commit fails check-pieces as the base does; the
  add-file commits build; both updates reproduce (30 and 151 files)
  with only the listed hand edits.
- 51666833641 (branch -r3): head again (deterministic, same md5), the
  published MIDI comparison (52 of 52; 96 of 105), and library
  appearance variants vDbn, vDsa, vDmy, vDakg, vDrmp, vDsx, vDspc and
  the vH counterparts.

## Outcome

- Removing the TextScript extra-offset overrides of CBDjoadab removes
  one StaffSymbol/TextScript contact per David part and paper (14) and
  adds none (vDxo1, vDxo2).
- Removing Clef.full-size-change, BarNumber.padding,
  RehearsalMark.padding, or the spacing variables respaces the scores
  and removes some contacts (and adds others).
- No ink past the page edge in vDstaff or vHstaff.

## Run 51669753360: rescan with glyphs resolved per font object

scan.py gave each font object a name of its own (`X<xref>-<name>`) before
scanning, so that a glyph takes its outline from its own subset; every PDF
had at least one font name shared by two subsets, and no glyph named a font
the page lacked (evidence/fonts.tsv).  The rescan only removes contacts,
all with a LyricText, LyricHyphen, LyricExtender, or TextScript glyph on one
side: head David score 435 (A4) and 425 (letter), was 468 and 475; David
parts 635 and 618, was 653 and 632; Hippolyte 929 and 920, was 999 and
1000; vDstaff 1563 and 1545; vHstaff 5522 and 5520.  The variant deltas of
vDxo, vDfscs, vHfsc, vHrmp, vDbn, vHbn, vDspc, vHspc, vDpad*, and vHpad keep
their removed contacts; only the counts of added contacts in the respacing
variants change.
