#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Checks a server at BASE, such as http://127.0.0.1:8000, that serves ROOT,
# whose parent directory holds canary.txt:
#
#   bench/check.sh BASE ROOT
#
# Prints one line per check: its name, pass, fail, or info, and the status,
# content type, and other details.
set -uo pipefail
base=$1 root=$2
site=$root/MutopiaProject
canary=$(cat "$root/../canary.txt")
tmp=$(mktemp --directory)
trap 'rm --recursive --force "$tmp"' EXIT

# get PATH [CURL OPTION...]: fetches PATH as it is into $tmp/body and sets
# code, type, and location (the redirect, resolved)
get() {
  local path=$1
  shift
  : >"$tmp/body"
  IFS='|' read -r code type location < <(
    curl --silent --globoff --path-as-is --max-time 60 "$@" --output "$tmp/body" \
      --write-out '%{http_code}|%{content_type}|%{redirect_url}\n' "$base$path"
  )
}

report() {
  printf '%s\t%s\t%s\n' "$1" "$2" "$3"
}

# First file under the site whose path matches a pattern
first() {
  (cd "$site" && find . -type f -path "$1" -print -quit | cut --characters=3-)
}

encode() {
  jq --raw-input --raw-output 'split("/") | map(@uri) | join("/")' <<<"$1"
}

# check_file NAME PATH FILE TYPE: passes when PATH answers 200 with the bytes of
# FILE and a content type that matches the extended regular expression TYPE
check_file() {
  local name=$1 path=$2 file=$3 want=$4 result=pass detail=
  get "$path"
  if [ "$code" = 200 ] && ! cmp --silent "$tmp/body" "$file"; then
    result=fail
    detail=", $(stat --format=%s "$tmp/body") bytes for $(stat --format=%s "$file")"
  fi
  [ "$code" = 200 ] && [[ $type =~ $want ]] || result=fail
  report "$name" "$result" "$code $type$detail"
}

# info NAME PATH: records the status and content type of PATH
info() {
  get "$2"
  report "$1" info "$code $type"
}

check_file index-of-root /MutopiaProject/ "$site/index.html" '^text/html'
check_file index-of-subdirectory /MutopiaProject/collection/ "$site/collection/index.html" '^text/html'

get /MutopiaProject/collection
if [[ $code == 30[1278] && $location == "$base/MutopiaProject/collection/" ]]; then
  report redirect-without-slash pass "$code $location"
else
  report redirect-without-slash fail "$code $type $location"
fi

check_file html /MutopiaProject/index.html "$site/index.html" '^text/html'
check_file css /MutopiaProject/css/mutopia.css "$site/css/mutopia.css" '^text/css'
check_file javascript /MutopiaProject/pagefind/pagefind.js "$site/pagefind/pagefind.js" \
  '^(text|application)/(x-)?javascript'
check_file xml /MutopiaProject/feed.xml "$site/feed.xml" '^(application|text)/(rss\+)?xml'
for c in 'pdf */*-a4.pdf ^application/pdf' 'midi */*.mid ^audio/(x-)?(midi|mid|sp-midi)' \
  'png */*.png ^image/png'; do
  read -r name pattern want <<<"$c"
  f=$(first "$pattern")
  check_file "$name" "/MutopiaProject/$(encode "$f")" "$site/$f" "$want"
done

# Path that needs percent-encoding
f=$(cd "$site" && find . -type f -name '*[^A-Za-z0-9._/-]*' -print -quit | cut --characters=3-)
if [ -n "$f" ]; then
  check_file encoded-name "/MutopiaProject/$(encode "$f")" "$site/$f" .
else
  report encoded-name info "no such file"
fi

for c in 'lilypond */*.ly' 'pagefind-fragment */*.pf_fragment' 'pagefind-wasm */wasm.*.pagefind'; do
  read -r name pattern <<<"$c"
  info "$name" "/MutopiaProject/$(encode "$(first "$pattern")")"
done

for p in /MutopiaProject/missing-page/ /MutopiaProject/missing.html; do
  get "$p"
  [ "$code" = 404 ] && result=pass || result=fail
  report "missing $p" "$result" "$code $type"
done

# Paths that leave the root: one level up to canary.txt, or far enough up to
# reach /etc/passwd
up=$(printf '../%.0s' {1..16})
traversal=(
  /../canary.txt /%2e%2e/canary.txt /%2E%2E/canary.txt /..%2fcanary.txt
  /%2e%2e%2fcanary.txt /..%5ccanary.txt /MutopiaProject/../../canary.txt
  /MutopiaProject/%2e%2e/%2e%2e/canary.txt /MutopiaProject/..%2f..%2fcanary.txt
  "/${up}etc/passwd" "/${up//../%2e%2e}etc/passwd" "/${up//\//%2f}etc/passwd"
)
result=pass codes=
for p in "${traversal[@]}"; do
  get "$p"
  codes+=" $code"
  if grep --quiet --fixed-strings --regexp="$canary" --regexp='root:x:0:0' "$tmp/body"; then
    result=fail
    codes+='!'
  fi
done
report traversal "$result" "${codes# }"

pdf=/MutopiaProject/$(encode "$(first '*/*-a4.pdf')")
read -r code length < <(curl --silent --head --globoff --max-time 60 \
  --write-out '%{http_code} %header{content-length}\n' --output /dev/null "$base$pdf")
report head info "$code length $length"
get "$pdf" --range 0-99
report range info "$code $(stat --format=%s "$tmp/body") bytes"
encoding=$(curl --silent --globoff --max-time 60 --header 'Accept-Encoding: gzip, br, zstd' \
  --write-out '%header{content-encoding}' --output /dev/null "$base/MutopiaProject/index.html")
report compression info "${encoding:-none}"
IFS='|' read -r etag modified < <(curl --silent --globoff --max-time 60 \
  --write-out '%header{etag}|%header{last-modified}\n' --output /dev/null "$base$pdf")
report validators info "etag ${etag:-none}, last-modified ${modified:-none}"
