<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: Guile regular expressions without a locale on macOS

The text procedures of the website of the Mutopia Project
(`site/haunt.scm`) with Guile regular expressions, as on master at
e47a25fe0, and with string and char-set procedures, as in
<https://github.com/MutopiaProject/MutopiaProject/pull/1236>.
`mutopia-guile-locale/check.scm` runs both on text with letters outside
ASCII, in Guile 3.0.11 from the Nixpkgs of the project's flake
(9166c1c574e3), under `env -i`, as in the sandbox of `nix build`.

Runners: `ubuntu-latest` and `macos-latest`.

Outcome, run 51218367505:

- GNU/Linux: both give the right results.
- macOS: the regular expressions shift their matches by one character
  for each letter such as ĉ or é before them.  The placeholder check
  finds `category}.` in "Tajpu nomon por serĉi inter la {category}.",
  and three other scans raise out-of-range errors.  Chinese text gives
  the right results.  The string procedures are right in every case.

Run 51215037366 failed before the check, since BSD tee on macOS has no
`--append`.
