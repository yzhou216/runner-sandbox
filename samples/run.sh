#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Format the samples and cinq's Markdown with rumdl at $1, writing results
# under $2.  Fails when the sample differs from the expected one, when a
# check after formatting is not clean, or when a second pass changes either.
set -euo pipefail
rumdl=$(realpath "$1")
out=$(realpath -m "$2")
here=$(dirname "$(realpath "$0")")
mkdir -p "$out"
"$rumdl" --version | tee "$out/version.txt"

config='[global]
line-length = 80

[MD013]
reflow = true
reflow-sentence-double-space = true

[MD064]
allow-sentence-double-space = true
'

work=$(mktemp -d)
printf '%s' "$config" > "$work/.rumdl.toml"
cp "$here/input.md" "$work/sample.md"
(cd "$work" && "$rumdl" fmt --no-cache sample.md) || true
cp "$work/sample.md" "$out/sample.md"
diff -u "$here/expected.md" "$work/sample.md" | tee "$out/sample.diff"
(cd "$work" && "$rumdl" check --no-cache sample.md && "$rumdl" fmt --no-cache sample.md)
cmp "$here/expected.md" "$work/sample.md"

# Sentence ends followed by two spaces
count() { cat "$@" | grep -oE '[.?!]["*_~)]*  ' | wc -l; }

git clone -q --depth 1 https://github.com/yzhou216/cinq "$work/cinq"
cd "$work/cinq"
git log -1 --format='cinq %H' | tee -a "$out/version.txt"
printf '# SPDX-License-Identifier: GPL-3.0-or-later\n\n%s' "$config" > .rumdl.toml
mapfile -t files < <(git ls-files '*.md')
echo "before: $(count "${files[@]}")" | tee "$out/cinq-counts.txt"
"$rumdl" fmt --no-cache "${files[@]}" > "$out/cinq-fmt.txt" 2>&1 || true
echo "after: $(count "${files[@]}")" | tee -a "$out/cinq-counts.txt"
git diff -- '*.md' > "$out/cinq.diff"
"$rumdl" check --no-cache "${files[@]}" > "$out/cinq-check.txt" 2>&1 || true
"$rumdl" fmt --no-cache "${files[@]}" > /dev/null 2>&1 || true
git diff -- '*.md' > "$out/cinq-twice.diff"
cmp "$out/cinq.diff" "$out/cinq-twice.diff"
