<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: every fix pull request and the strict CI stack merged into master, engraved from a cold start with the strict pages.yml of #1221

`mutopia-integration/tree` is a snapshot of a local merge of
MutopiaProject/MutopiaProject master with these, in this order:

- the strict CI stack, #1218, #1220, and #1221, rebased onto master;
- #1223 (preview-first-page), rebased onto master;
- the heads of #1178 (3b6945db1), #1180 (200b6cbe0), #1181 (d02faf200),
  #1182 (8f67cd663), #1183 (efb77084e), #1185 (2b98cb87e), #1186
  (c1293b0b5), #1188 (2d78c6744), #1189 (e5707c059), #1190 (88d39bf06),
  and #1191 (df5af07a0).

#1189 conflicts with master's a7a4cb420 in
`ftp/BachJS/BWV36b/bwv0036b/bwv0036b-lys/common/title_section.ily`.  The
merge keeps master's two literal title lines and the `\normal-weight` of
#1189.

`.github/workflows/mutopia-integration.yml` runs the jobs of the strict
`pages.yml` of #1221, on `ubuntu-latest`, without caches or the steps of
GitHub Pages.  Sixteen `pieces` jobs run `make pack` on a shard each.
`site` runs `make unpack`, `make site`, `make summary`, and
`make --keep-going check`.  `flake` runs `nix flake check` on
`ubuntu-latest` and `macos-latest`, as `check.yml` does.

| Run | Snapshot | Result |
|---|---|---|
| [50921706323](https://github.com/yzhou216/runner-sandbox/actions/runs/50921706323) | e8dc3a040: master dc08d79ce, stack at 64c1680e4 | 2130 engraved, 0 failed.  `check` failed only `check-typesetters` (MozartWA/KV594/Fantasia: Felix.Braun@mail.McGill.ca) and `check-instruments` (SzervacA/REMIX_AE_I: 2 solo instruments).  `nix flake check` passed on both systems. |
| [50927523115](https://github.com/yzhou216/runner-sandbox/actions/runs/50927523115) | 0a3cd5e95: master e39b661e5, stack with the KV594 and REMIX_AE_I fixes added to #1220 | 2130 engraved, 0 failed.  `make --keep-going check` passed.  `nix flake check` passed on both systems.  Every job succeeded. |

The `pieces` jobs took 3 to 17 minutes each from a cold start, and `site`
took 2 minutes.
