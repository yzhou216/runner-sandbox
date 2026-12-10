#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Add the sandbox-only probe to a milestone-2 snapshot, the same way for
# every snapshot:
#
#   instrument.sh SNAPSHOT
#
# Copies probe.rs into client/src/, registers its plugin in build_app, times
# redraw_board and redraw_side_board, and counts the tiles that paint_tile
# repaints.  Fails unless each pattern matches exactly once.

set -euo pipefail

root=$(cd "$(dirname "$0")" && pwd)
src=$1/client/src

cp "$root/probe.rs" "$src/probe.rs"

# Insert a line after the one match of a Perl regex in a file
insert() {
  PATTERN=$2 LINE=$3 perl -0pi -e '
    my $count = () = /$ENV{PATTERN}/g;
    die "$ARGV: $count matches for $ENV{PATTERN}\n" unless $count == 1;
    s/($ENV{PATTERN})/$1\n$ENV{LINE}/;
  ' "$1"
}

insert "$src/lib.rs" '(?m)^pub mod ui;$' 'pub mod probe;'
insert "$src/lib.rs" '(?m)^pub fn build_app\(.*\) \{$' \
  '    app.add_plugins(probe::ProbePlugin);'
insert "$src/board.rs" '(?ms)^pub fn redraw_board\(.*?^\) \{$' \
  '    let _probe = crate::probe::Span::new(&crate::probe::REDRAW_BOARD);'
insert "$src/board.rs" '(?ms)^pub fn redraw_side_board<.*?^\) \{$' \
  '    let _probe = crate::probe::Span::new(&crate::probe::REDRAW_SIDE);'
insert "$src/board.rs" '(?m)^    if block\.color != color \{$' \
  '        crate::probe::painted();'
