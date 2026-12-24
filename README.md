<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia #1218 review at 807f8d30b: mutopiacomposer check on macOS awk and end to end

Review of MutopiaProject/MutopiaProject#1218 (catalog-keys) at
807f8d30b, base d3de81b29, with LilyPond 2.26.0 of the flake.

Run 51616246651
(<https://github.com/yzhou216/runner-sandbox/actions/runs/51616246651>),
all jobs passed:

- mac-awk (macos-latest, macOS 26.7.3, awk version 20200816): the awk
  program of the check, `mutopia-review-1218e/check.awk`, gives on the
  cases in `mutopia-review-1218e/awkcases` the same keys as gawk,
  `gawk --posix`, mawk, BusyBox awk, and nawk of nixpkgs run locally.
  Over every LilyPond file under ftp/ at the head it reports nothing.
- e2e (ubuntu-latest): `engrave-piece.sh` on scratch pieces.  Fails
  with the message: unknown key with composer set, unknown key taken
  from the catalog, key in a nested .ily, CRLF unknown key, empty key,
  key after a `;` comment of Scheme.  Passes: known `#"KEY"` with
  composer, keys in line and block comments, CRLF known key, known key,
  `title = "T"mutopiacomposer = "X"`.  Known `#"KEY"` without composer
  fails on the rule of the published source.  A broken or missing
  catalog stops the script with status 1 and no metadata.
- pieces (base, head): MozartWA/KV299/Mozart-Concerto,
  ElgarE/there-is-sweet-music, and WadeJF/adeste engrave with status ok
  at both; every PDF and MIDI file is byte for byte the same, only the
  source archive of the Elgar piece differs, and the metadata differs
  only in the size of that archive.
