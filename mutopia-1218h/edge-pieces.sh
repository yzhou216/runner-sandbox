#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Scratch pieces from BachJS/BWV776/bach-invention-05, whose header sets
# composer on line 9 and mutopiacomposer = "BachJS" on line 15
set -o errexit -o nounset -o pipefail -o xtrace
src=ftp/BachJS/BWV776/bach-invention-05/bach-invention-05.ly
mk() {
  mkdir -p "ftp/BachJS/BWV776/zz-$1"
  sed "$2" "$src" >"ftp/BachJS/BWV776/zz-$1/zz-$1.ly"
  sed --quiet '1,20p' "ftp/BachJS/BWV776/zz-$1/zz-$1.ly"
}
# e1: no composer, known #"KEY": fails on the rule of the published source
mk e1 '9d; s/^  mutopiacomposer = .*/  mutopiacomposer = #"BachJS"/'
# e2: composer, unknown key: fails on the check before LilyPond
mk e2 's/^  mutopiacomposer = .*/  mutopiacomposer = "NoSuchKey"/'
# e3: composer, known #"KEY": passes
mk e3 's/^  mutopiacomposer = .*/  mutopiacomposer = #"BachJS"/'
# e4: no composer, unknown keys in comments: passes
mk e4 '9d; 15a\  % mutopiacomposer = "Nope1"\n  %{ mutopiacomposer = "Nope2" %}'
# e5: composer, unknown key straight after a closing quote: not read
mk e5 '15a\  subtitle = "x"mutopiacomposer = "Nope3"'
# e6: no composer, unknown key: fails on the check, once
mk e6 '9d; s/^  mutopiacomposer = .*/  mutopiacomposer = "NoSuchKey"/'
