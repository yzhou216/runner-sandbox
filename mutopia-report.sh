#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Report in Markdown of a full build of the Mutopia Project, run in the
# directory of its snapshot after make pieces and make site: what engraved,
# what failed, how long it took, and how big the output is.

set -o errexit -o nounset -o pipefail

find build/meta -name '*.json' -print0 | xargs -0 cat | jq --slurp '.' >all-meta.json
jq --raw-output '.[] | select(.status != "ok") | .path' all-meta.json | sort >build/failed.txt

mb() { awk '{ printf "%.1f MB", $1 / 1e6 }'; }

printf '# Mutopia build report\n\n'
printf '## Pieces\n\n'
jq --raw-output '
  def pct(a; b): if b == 0 then "0" else (100 * a / b | floor | tostring) end;
  length as $n
  | (map(select(.status == "ok")) | length) as $ok
  | (map(select(.lilypond.converted)) | length) as $conv
  | (map(select(.lilypond.converted and .status == "ok")) | length) as $convok
  | (map(select(.lilypond.converted | not)) | length) as $cur
  | (map(select((.lilypond.converted | not) and .status == "ok")) | length) as $curok
  | "| | Pieces | Engraved | Share |",
    "|---|---|---|---|",
    "| All | \($n) | \($ok) | \(pct($ok; $n))% |",
    "| Converted with convert-ly | \($conv) | \($convok) | \(pct($convok; $conv))% |",
    "| Already current | \($cur) | \($curok) | \(pct($curok; $cur))% |",
    "",
    "Engraving time per piece, summed over all pieces: \(map(.seconds // 0) | add) s",
    ""
' all-meta.json

printf '### Failures by declared LilyPond series\n\n| Series | Pieces | Failed |\n|---|---|---|\n'
jq --raw-output '
  map(. + {series: (.lilypond.declared // "" | split(" ")[0] // "" | split(".")[0:2] | join(".") | if . == "" then "none" else . end)})
  | group_by(.series) | sort_by(.[0].series | split(".") | map(tonumber? // 0))
  | .[] | "| \(.[0].series) | \(length) | \(map(select(.status != "ok")) | length) |"
' all-meta.json

printf '\n### Most common first error\n\n```\n'
sed 's#^#build/logs/#; s#$#.log#' build/failed.txt |
  xargs -d '\n' -r grep -h -m1 -oE 'error: .{0,60}' |
  sed -E 's/`[^'\'']*'\''/`X'\''/g; s/[0-9]+/N/g' | sort | uniq -c | sort -rn | awk 'NR <= 15'
printf '```\n\n## Time\n\n| Shard | Seconds | CPUs | Pieces |\n|---|---|---|---|\n'
cat build/times/shard-*.tsv | sort -n | awk -F'\t' '{ printf "| %s | %s | %s | %s |\n", $1, $2, $3, $4 }'
printf '\nSite: %s s\n\nSlowest pieces:\n\n' "$(cut -f2 build/times/site.tsv 2>/dev/null || echo '?')"
jq --raw-output 'sort_by(-(.seconds // 0)) | .[0:10][] | "- \(.path): \(.seconds) s"' all-meta.json

total=$(du -sb dist | cut -f1)
ftp=$(du -sb dist/ftp | cut -f1)
printf '\n## Size\n\n| Part | Size |\n|---|---|\n'
printf '| dist | %s |\n' "$(echo "$total" | mb)"
printf '| dist/ftp | %s |\n' "$(echo "$ftp" | mb)"
printf '| dist without ftp | %s |\n' "$(echo "$((total - ftp))" | mb)"
printf '| dist/pagefind | %s |\n' "$(du -sb dist/pagefind | cut -f1 | mb)"
printf '| files in dist | %s |\n' "$(find dist -type f | wc -l)"
jq --raw-output '
  map(.sizes // {} | to_entries[]) | group_by(.key)
  | .[] | "| \(.[0].key) files | \(map(.value) | add / 1e6 | . * 10 | floor / 10) MB |"
' all-meta.json
printf '\nLargest pieces:\n\n'
jq --raw-output '
  map(select(.sizes) | {path, total: ([.sizes[]] | add // 0)}) | sort_by(-.total) | .[0:10][]
  | "- \(.path): \(.total / 1e6 | . * 10 | floor / 10) MB"
' all-meta.json
printf '\nLargest files:\n\n'
find dist -type f -printf '%s %P\n' | sort -rn | awk 'NR <= 10' | awk '{ printf "- %s: %.1f MB\n", $2, $1 / 1e6 }'
