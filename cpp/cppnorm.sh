# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Print the non-blank lines that cpp output FILE attributes to source MAIN, as
# line:text, following its line markers
#   bash cppnorm.sh MAIN FILE
main=$1; cur=; n=0
while IFS= read -r l; do
  if [[ $l =~ ^#(line)?\ ([0-9]+)\ \"([^\"]*)\" ]]; then
    n=${BASH_REMATCH[2]}; cur=${BASH_REMATCH[3]}; continue
  fi
  [[ $cur == "$main" && $l =~ [^[:space:]] ]] && printf '%s:%s\n' "$n" "$l"
  n=$((n+1))
done < "$2"
