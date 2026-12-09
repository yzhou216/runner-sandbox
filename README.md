<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# ghc-bootstrap: GHC 6.2.2 to 9.0.2 from source in Nixpkgs, and 9.4.8 on it

This session built the climb of
[andreabedini/ghc-bootstrap](https://github.com/andreabedini/ghc-bootstrap)
(rev 436cc101) from `haskell.compiler.ghc622Bootstrap` to GHC 9.0.2.  Each
link is built by the one before it, from the yzhou216/nixpkgs branch
`ghc-bootstrap-503150-climb`.  It also built Nixpkgs' own GHC 9.4.8 with
`bootPkgs = haskell.packages.ghc902Bootstrap` in place of `ghc902Binary`.
The links are 6.6, 6.10.4, 6.12.3, 7.4.2, 7.8.4, 8.0.2, 8.4.4, 8.8.4 and
9.0.2, all on x86_64-linux.

`climb/build.nix` calls the bootstrap scope as `haskell-packages.nix` does.
It adds a smoke test for each link, which compiles and runs upstream's test
programs (T2.hs for 6.6, T3.hs from 6.10.4) and a GMP check.
`climb/target.env` names the commit and the attributes.  The workflow
`ghc-bootstrap-climb.yml` chains up to six `ubuntu-24.04` jobs of 300
minutes of building each.  Each job starts from the previous job's binary
cache artifact and stops with SIGINT at its budget.

## Runs

- 48259045000 at 47a682fd: ghc622, ghc66 and the 6.6 smoke test built
  (build status 0).  The job is red because of two workflow bugs.  The logs
  directory was created before the checkout, which empties the workspace,
  and the cache export used `nix copy --no-recursive`.  A binary cache
  refuses a path whose references it lacks, and the signed references had
  been left out.  Both are fixed in bd3e5bd, where the export copies
  closures.
- 48306480423 at d423f2a5 (the tree of e63964a5): every link, every smoke
  test and ghc948 built, in two steps.  Step 1 built 6.2.2 (about 3 h 40 min) and
  6.6, and was interrupted in 6.10.4.  Step 2 built 6.10.4 through 9.0.2 in
  3 h 25 min, then 9.4.8 in 53 min.  The binary cache artifact after step 1
  was 320 MB.
