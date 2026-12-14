<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: plan for fixing the 312 pieces that fail to engrave

Of the 390 pieces that failed to engrave with LilyPond 2.26.0 in
<https://github.com/yzhou216/runner-sandbox/tree/mutopia/2026-12-14-failure-triage>,
78 are left to open pull requests: 69 hymns to #1177, 8 pieces to #1149, and
VivaldiA/O8/winter to #1085.  Each file in [mutopia/lists](mutopia/lists)
holds the rows of `pieces.tsv` of the triage for one workstream, and each
piece is in one file only.  `entries.tsv` is the tooling workstream, on top
of `build-system` (#1172).
