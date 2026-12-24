# mutopia: review of MutopiaProject #1221 (strict CI): pages.yml pass and fail paths, full nix build

Session branch of a review of MutopiaProject pull request 1221
<https://github.com/MutopiaProject/MutopiaProject/pull/1221> at
547004955 (".github/workflows: build every piece on pull requests and
require make check" cd3105295, "flake: run make check in the build of
every piece" 547004955).

The root holds the MutopiaProject tree at 547004955, so that its
pages.yml runs as the project's own workflow, with these changes:

- pages.yml also runs on a push to this branch, and a stand-in step
  replaces actions/configure-pages, since the sandbox has no Pages site.
  It gives the outputs and the GITHUB_PAGES variable that
  MutopiaProject run 51472787436 had.
- check.yml and lint.yml, which the pull request does not change, are
  removed.
- This README.md replaces the project's.
- mutopia-review-1221-nix-build.yml builds packages.default with
  nix build, on ubuntu-latest after wimpysworld/nothing-but-nix.
- mutopia-review-1221-result.yml tests the logic of the result job.

All runners are ubuntu-latest.

## Runs

- 51538698083, pages.yml on push of 51b034030 (the stand-in for a push
  to master), from a cold start: every shard engraved, ran
  actions/cache/save, and uploaded its shard; site ran make site, make
  summary, and make --keep-going check, which passed, then
  upload-pages-artifact (1280 MB); deploy was skipped, since the ref is
  not master; result passed.  16 caches pieces-K-of-16-51b0340... saved.
- 51538698077, result logic: a-pieces (2) failed, a-site skipped,
  a-result failed; b-site failed, b-result failed; c-result passed.
- 51538698070, nix build .#default: passed in about 1 h 45 min (build
  phase 1 h 38 min); the check phase ran "make -j4 check" over every
  piece and passed; result/ is 1.4 GB with 2131 pieces.
- 51541641644, pages.yml on pull_request of scratch pull request #2,
  branch mutopia/2026-12-24-review-1221-break-a (1d3abf64c), into this
  branch.  Attempt 1: pieces (3) failed in cachix/install-nix-action
  (download of Nix: TLS error), so site was skipped and result failed.
  Attempt 2 (rerun of the failed jobs): each shard restored
  pieces-K-of-16-51b0340... of the base branch and skipped
  actions/cache/save; site failed at make --keep-going check with
  check-pieces (Traditional/soldiers-joy), check-glyphs
  (GruberFX/stille-nacht), check-typesetters (PapezikR/twelvetone),
  check-instruments (Traditional/StColumba), check-styles
  (HughesJ/CwmRhondda), and check-books (sorop1) failing;
  upload-pages-artifact was skipped, deploy skipped, result failed.
  HastingsT/TopLady, with 4 "bar check failed" warnings and status ok,
  is in no list: a warning does not fail the check.
- 51541647198, pages.yml on pull_request of scratch pull request #3,
  branch mutopia/2026-12-24-review-1221-break-b (cb2949617), which adds
  ftp/ZzNoSuchComposer/Austria: shard 13 engraved only that piece, make
  site passed, check-composers failed (1 of 324 composer directories),
  upload-pages-artifact skipped, result failed.

Both scratch pull requests are closed.
