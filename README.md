<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1180 at ee15466cd with LilyPond 2.26.0, commit by commit

Second fresh review of <https://github.com/MutopiaProject/MutopiaProject/pull/1180>,
branch treewide/other-2 at ee15466cdc07568c8a53fe9a8fbf17b8b95b9ec2 on
treewide/unfold-repeats at da3996558abee617f55b168df75504ed74edcdce, 61
commits, 12 piece directories.  Every job runs on ubuntu-latest (GNU/Linux
amd64) in the Nix dev shell of the state, with LilyPond 2.26.0 and
build-aux/engrave-piece.sh, for A4 and letter, once as the build of master
does and once with point-and-click links.  The scripts are in
`mutopia-review-1180b/`; `mkstates.py` writes `states.json` from the
commits and `variants.tsv`, and `patches/` holds the variants.

Runs are recorded below as they finish.
