<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1186 at 853506d6c with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1186>,
branch treewide/convert-ly-gaps at 853506d6caad37943bf86af8f00e561738f91c65
on treewide/entries at 3541cb1b86ff9532e145c0e9e90565157ece4aa5, 93 commits.
All jobs run on ubuntu-latest (GNU/Linux amd64) in the Nix dev shell of the
project, with LilyPond 2.26.0.  The scripts are in `mutopia-review-1186/`.

## Runs

- 51518634786 <https://github.com/yzhou216/runner-sandbox/actions/runs/51518634786>:
  each of the 49 pieces at the base and at each commit that changes it, 163
  states, engraved with point-and-click and measured (contacts, gaps,
  systems, pages, MIDI notes); convert-ly 2.26.0 and nix fmt on the parent
  of each update commit, and nix fmt at each of the 93 commits.  All engrave
  jobs succeed; every update commit reproduces apart from the hand edits
  its message lists, and nix fmt changes nothing at any commit.
- 51525745356 <https://github.com/yzhou216/runner-sandbox/actions/runs/51525745356>:
  29 variants at the heads, each removing one kind of the piece's own
  offset or direction code (Ippolitov-Ivanov, Archangelsky, Rumores,
  Dandrieu, Chopin, vanduyse4) or reverting one Rumores cleanup commit in
  2.26 syntax, and 7 heads measured again with the source text of each
  contact.
- 51529209915 <https://github.com/yzhou216/runner-sandbox/actions/runs/51529209915>:
  the Schubert and Alyabyev offset removals; the engrave jobs fail in the
  measure step, as `inspect.py` shadowed the `inspect` module.  The inspect
  job finds the "cresc." and "dim." texts of elias_32 and vanduyse4 at the
  head with their point-and-click links.
- 51529794979: cancelled, as run 51529209915.
- 51530601236 <https://github.com/yzhou216/runner-sandbox/actions/runs/51530601236>:
  the 9 variants of run 51529209915 again, and french-suite-3 and
  beethoven_sextet without `ragged-bottom = ##t`.

`variants.tsv` names each variant, its piece, the state its patch in
`patches/` applies to, and the state it is compared with.
