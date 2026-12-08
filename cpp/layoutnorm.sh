# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Read cppnorm.sh output and print each line as line:column|text, the column
# of its first non-blank with tab stops every 8 as in Haskell, and runs of
# blanks inside the text squeezed
while IFS= read -r l; do
  n=${l%%:*}; x=${l#*:}; col=0
  while [[ $x == [[:blank:]]* ]]; do
    if [[ $x == $'\t'* ]]; then col=$(( (col / 8 + 1) * 8 )); else col=$((col + 1)); fi
    x=${x:1}
  done
  x=${x//$'\t'/ }; x=${x//$'\r'/ }
  while [[ $x == *"  "* ]]; do x=${x//  / }; done
  printf '%s:%s|%s\n' "$n" "$col" "${x% }"
done
