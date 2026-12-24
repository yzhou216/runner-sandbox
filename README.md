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
