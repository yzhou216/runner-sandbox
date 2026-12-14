# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Functions of engrave-piece.sh of MutopiaProject/MutopiaProject at
# a4f174ed9, for the scripts of this directory to source.

bom=$'\xef\xbb\xbf'
version_re="^(${bom})?[[:space:]]*\\\\version[[:space:]]*\"([0-9]+(\\.[0-9]+)*)\""

series_of() {
  [[ $1 =~ ^[0-9]+\.[0-9]+ ]] && printf '%s\n' "${BASH_REMATCH[0]}"
}

sources_under() {
  find "$1" -type f \( -name '*.ly' -o -name '*.ily' -o -name '*.lyi' \) ! -name '.*' | sort
}

version_of() {
  sed -nE "/${version_re}/{s/${version_re}.*/\\2/p;q}" "$1"
}

# Entries as engrave-piece.sh finds them, with the change of entries.diff
# of the failure triage: X.ly is no entry when another file includes it
entries_of() {
  local dir=$1 base=${1##*/} included file entry
  included=$(sources_under "$dir" |
    xargs -r -d '\n' grep -ohE '\\include[[:space:]]+"[^"]+"' |
    sed -E 's/.*"([^"]+)"$/\1/; s#.*/##' | sort -u) || true
  for file in "$dir/$base.ly" "$dir/$base-lys/$base.ly"; do
    if [[ -f $file ]] && ! grep -qxF -- "$base.ly" <<<"$included"; then
      printf '%s\n' "$file"
      return 0
    fi
  done
  for file in "$dir"/*.ly "$dir"/*-lys/*.ly; do
    entry=${file##*/}
    if [[ -f $file && ${entry,,} != *header* ]] &&
      ! grep -qxF -- "$entry" <<<"$included"; then
      printf '%s\n' "$file"
    fi
  done
}

# Lowest version that the files of a directory declare
lowest_of() {
  sources_under "$1" | xargs -r -d '\n' sed -nE "s/${version_re}.*/\\2/p" | sort -uV | head -n 1
}
