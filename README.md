<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: website preview of the Abegg Variations (MutopiaProject#1235) with the MIDI player of site-midi 1309f2fcc on site-rust d58185f03, built on master's shards and served through a Cloudflare quick tunnel

[mutopia-abegg-preview.yml](.github/workflows/mutopia-abegg-preview.yml)
checks out site-rust of MutopiaProject/MutopiaProject (#1233) at
d58185f03, applies `mutopia-midi.patch` (the unpushed player commit
1309f2fcc, GPL-3.0-or-later, as the project) and `mutopia-abegg.patch`
(29d721321, the commit of #1235, CC0-1.0, as the piece), unpacks the
shards of run 51040308238 (the Pages run of master e47a25fe0), builds the
site, and serves it through a Cloudflare quick tunnel for 240 minutes.
