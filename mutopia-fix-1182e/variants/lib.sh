# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Functions for the variant scripts, which run in the MutopiaProject
# checkout with SESSION set to the session directory

# edit FILE LINE SUBSTITUTION: applies the Perl substitution to line LINE
# of FILE and fails when it does not match
edit() {
  N=$2 perl -i -pe "if (\$. == \$ENV{N}) { $3 or die \"no match at line \$.\\n\" }" "$1"
}

# delete FILE TEXT: deletes the one line of FILE that is TEXT
delete() {
  test "$(grep -c -x -F -- "$2" "$1")" = 1
  T=$2 perl -i -ne 'print unless $_ eq "$ENV{T}\n"' "$1"
}

# check FILE COUNT: shows the change of FILE against BASE, the session
# directory unless set, and checks that COUNT lines differ, counting a
# changed line twice
check() {
  diff -u -- "${BASE:-$SESSION}/$1" "$1" || true
  test "$(diff -- "${BASE:-$SESSION}/$1" "$1" | grep -c '^[<>]')" = "$2"
}

# old PIECE: puts the files of PIECE in old/ftp of the session directory in
# place of those of the snapshot and makes them the BASE of check
old() {
  test -n "$1"
  rm -rf -- "ftp/$1"
  cp -a -- "$SESSION/old/ftp/$1" "ftp/$1"
  find "ftp/$1" -xtype l -print -delete
  BASE=$SESSION/old
}
