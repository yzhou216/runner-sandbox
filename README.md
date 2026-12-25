# Review of MutopiaProject#1183 (treewide/entries) commit by commit, LilyPond 2.26.0, A4 and letter

Session branch `mutopia/2026-12-25-review-1183d`: a fresh review of
<https://github.com/MutopiaProject/MutopiaProject/pull/1183>, first at
1c1894606 and then at e59e763c6, on treewide/pitch at 1b772e632.  Each
commit and its parent are engraved with the build of the commit,
point-and-click on, plus the variants in `mutopia-review-1183d/patches`,
and measured with `mutopia-review-1183d/measure.py` (ink contacts at
distance 0, gaps between staves and systems, ink outside the paper, MIDI
notes).  `compare.py` compares each state with its parent.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51704884109>
  (`mutopia-review-1183d.yml`, `states.json`, success): the 19 commits of
  1c1894606 and their parents, the variants k-nocresc, k-cresc, k-nosize,
  o-deprecated, o-nocresc, and the direct engraving of the O76 and
  vivaldi-o3 subdirectories (`direct.diff`); `nix fmt` and `lint-commits`
  at every commit, both clean.  The letter score of k-nosize is measured
  before the fix of `turned()` and has false contacts on page 36.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51707363802>
  (`mutopia-review-1183d-2.yml`, `states2.json`, success): the k130
  commits of e59e763c6 from a6d357e3f, with 0b0ec2313, and op76-n1 at
  aacce29d5 without the `\pageBreak` of `violinIIBreakIV`; `nix fmt` and
  `lint-commits` at every commit of e59e763c6, both clean.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51709410230>
  (`mutopia-review-1183d-3.yml`, `states3.json`, success): op76-n3 at
  e59e763c6 without the `\break` at the ends of the theme, Var. II, and
  Var. III; op76-n1 without the staff size of `violin2.ly`; op76-n3 and
  op76-n6 without the staff size of `score.ly`.  None of them lowers the
  number of compressed pages of a file.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51710657189>
  (`mutopia-review-1183d-4.yml`, `states4.json`, success): k130 and
  op76-n1 to op76-n5 at e59e763c6 without `\noTupletBracket`.  The
  tuplet numbers keep every contact with staff lines; the brackets add
  contacts.

Counts by `mutopia-review-1183d/tuplets2.py` of tuplet numbers on outer
staff lines at e59e763c6, either side: k130 66, op76-n1 16, op76-n2 8,
op76-n3 104, op76-n4 76, op76-n5 4, op76-n6 0, vivaldi-o3 571; on inner
lines only: k130 54, op76-n3 40, op76-n4 24, vivaldi-o3 136.
