<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs: fix more __structuredAttrs regressions (yt-dlp, k3s, npm, yarn, gradle, octave, tcl, lisp, haredo, GNUstep)

Follow-up to <https://github.com/NixOS/nixpkgs/pull/601678#pullrequestreview-6319547151>.
Fixes are on yzhou216/nixpkgs branches `structured-attrs-more` (master set),
`structured-attrs-more-npm` and `structured-attrs-more-tcl` (staging sets),
with commits listed in `sam/revs.sh`.

Runner: `ubuntu-latest` (x86_64-linux) with nothing-but-nix and
install-nix-action.

## Runs

- 49157594963: before builds at the base revision (NixOS/nixpkgs
  6323e7ef1749) and the CI eval baseline.
- 49158688439: CI eval per commit group, then cancelled (after builds used
  an outdated combined head).
- 49160191561: after builds from each split branch, all green.

## Outcome

| Package | Before | After |
| --- | --- | --- |
| yt-dlp | wrapper PATH holds literal `"` around rtmpdump and atomicparsley | no quotes |
| ghui | `npm run build:cli --no-audit` (`--no-fund` dropped) | `--no-audit --no-fund` |
| octave-statistics | required packages: `io` only | `io` and `datatypes` |
| k3s-bundle | CGO_CFLAGS not exported | `go env CGO_CFLAGS` shows both defines |
| css-variables-language-server, gorm, spellchecker-cli, treecat, tcl-expect, sbcl-alexandria, smithy-cli | build | build |

Rebuilds per group (x86_64-linux plus aarch64-darwin, CI eval): pkgs 125,
gradle 176, octave 57, haredo 2, gnustep 52, yarn 128, lisp 411 (master);
npm 15515, tcl 63775 (staging).
