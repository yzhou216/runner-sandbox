#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: merge-unisons.sh MUTOPIA
#
# Experiment, not a fix: sets midiMergeUnisons in the MIDI scores of the two
# horn concertos of MutopiaProject in MUTOPIA, which follow \unfoldTremolos,
# so that LilyPond 2.26 merges each note into a note of the same pitch that
# sounds in the same track, as the LilyPond 2.13 that made the published
# MIDI files did.

set -o errexit -o nounset -o pipefail

cd -- "$1"
for file in ftp/MozartWA/KV447/MozartHornConcerto3/MozartHornConcerto3-lys/score.ly \
  ftp/MozartWA/KV495/MozartHornConcerto4/MozartHornConcerto4-lys/Score.ly; do
  perl -0 -pi -e 's/(\\unfoldTremolos\s*<<)/$1 \\set Score.midiMergeUnisons = ##t/ or die "no MIDI score in $ARGV\n"' "$file"
done
git diff -- ftp/MozartWA
