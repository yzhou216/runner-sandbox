<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the hash of LilyPond in the stamps

[mutopia-lilypond-hash.yml](.github/workflows/mutopia-lilypond-hash.yml)
checks that make engraves a piece and the collection books again when the hash
of the lilypond on the PATH changes, and nothing when it does not, at
`collection-pages` c8bb47bb1 of MutopiaProject/MutopiaProject (#1172, #1176).
