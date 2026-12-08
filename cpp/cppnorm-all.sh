# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Print the non-blank lines of cpp output FILE as file@line:text, following its
# line markers, for every file the output draws lines from.  Unlike cppnorm.sh,
# which keeps only the lines of one source, this keeps what #include brings in,
# such as the primop-*.hs-incl tables of PrimOp.lhs
#   bash cppnorm-all.sh FILE
cur=; n=0
while IFS= read -r l; do
  if [[ $l =~ ^#(line)?\ ([0-9]+)\ \"([^\"]*)\" ]]; then
    n=${BASH_REMATCH[2]}; cur=${BASH_REMATCH[3]}; continue
  fi
  [[ $l =~ [^[:space:]] ]] && printf '%s@%s:%s\n' "$cur" "$n" "$l"
  n=$((n+1))
done < "$1"
