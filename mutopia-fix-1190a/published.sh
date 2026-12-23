# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Published files of a piece on mutopiaproject.org, whose names follow the
# main file of the piece and not always its directory, as in
# BeethovenLv/O17/BeethovenHornSonata-mids.zip.

# Names of the files of the directory of PIECE that match the extended
# regular expression RE
published_files() {
  local piece=$1 re=$2
  curl --silent --fail --location --retry 3 "https://www.mutopiaproject.org/ftp/$piece/" |
    grep -o -E 'href="[^"?/][^"/]*"' | sed -E 's/^href="(.*)"$/\1/' | grep -E "$re" | sort -u
}

# Fetch of the published files of PIECE that match RE into DIR, with zip
# archives extracted
published_fetch() {
  local piece=$1 re=$2 dir=$3 f
  mkdir -p "$dir"
  for f in $(published_files "$piece" "$re"); do
    curl --silent --fail --location --retry 3 -o "$dir/$f" "https://www.mutopiaproject.org/ftp/$piece/$f" || continue
    if [[ $f == *.zip ]]; then
      unzip -q -o -j -d "$dir" "$dir/$f" && rm -f "$dir/$f"
    fi
  done
}
