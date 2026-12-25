# Fix round of MutopiaProject pull request 1185 with LilyPond 2.26.0

Engraves the series of `treewide/pitch` made in this round (head in
`mutopia-fix-1185/series.bundle`, on `treewide/other-1` at 1cdb16c7d)
on `ubuntu-latest` with LilyPond 2.26.0 from Nix, with the scripts of
mutopia/2026-12-24-review-1185: every commit of the 8 pieces that this
round changes, the head of the other 22 pieces, and 43 variants of the
head; reproduces the update commits; and runs `make --keep-going check`
for the 30 pieces on `strict-ci` with the series merged, `LC_ALL=C`.

## Runs

All on `ubuntu-latest`.

- 51644675463 (bf00497): head ea3a453c7, 127 states, reproduce, strict.
  All jobs passed.
- 51682374581 (fcdce5e): head cbfcdcb1c, 19 states.  All jobs passed.
- 51724834373 (abe4deb): head 1f4bbc925, 28 states, organ pieces
  measured with each page turned (rotscan).  All jobs passed.
- 51757395963 (cf9570c): failed at the measurement; the runner's
  nixpkgs had moved.  5d5aa6c pins the measurement Python.
- 51758211321 (5d5aa6c): head 3a0911f92, 14 states, reproduce, strict.
  All jobs passed.
- 51760657167 and 51760841653: cancelled, superseded by later pushes.
- 51761426013 (ddf4d0f): head f9776745c, 13 states, reproduce, strict.
  All jobs passed: every update commit reproduced, `nix fmt` changes
  none of the 98 commits, `make --keep-going check` passes with only
  the 10 "Going back in MIDI time" of PremierLivre.

The series, with its final messages, was pushed to `treewide/pitch`
as 6eb23632f on `treewide/other-1` 86aa1bb09, with the trees of
f9776745c for the 30 pieces.
