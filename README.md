# Fix round of MutopiaProject pull request 1185 with LilyPond 2.26.0

Engraves the series of `treewide/pitch` made in this round (head in
`mutopia-fix-1185/series.bundle`, on `treewide/other-1` at 1cdb16c7d)
on `ubuntu-latest` with LilyPond 2.26.0 from Nix, with the scripts of
mutopia/2026-12-24-review-1185: every commit of the 8 pieces that this
round changes, the head of the other 22 pieces, and 43 variants of the
head; reproduces the update commits; and runs `make --keep-going check`
for the 30 pieces on `strict-ci` with the series merged, `LC_ALL=C`.

## Runs

Pending.
