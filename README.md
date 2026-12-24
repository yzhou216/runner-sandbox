# mutopia: review of MutopiaProject #1221 (strict CI): pages.yml pass and fail paths, full nix build

Session branch of a review of MutopiaProject pull request 1221
<https://github.com/MutopiaProject/MutopiaProject/pull/1221> at
547004955.  The root holds the MutopiaProject tree at 547004955, so that
its pages.yml runs as the project's own workflow, with these changes:

- pages.yml also runs on a push to this branch, and a stand-in step
  replaces actions/configure-pages, since the sandbox has no Pages site.
- check.yml and lint.yml, which the pull request does not change, are
  removed.
- This README.md replaces the project's.
- mutopia-review-1221-nix-build.yml builds packages.default with
  nix build.
- mutopia-review-1221-result.yml tests the logic of the result job.

Results follow once the runs finish.
