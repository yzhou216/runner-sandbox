#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: corpus.sh DIR
#
# Writes the test files of the awk program of the check into DIR.
set -o errexit -o nounset
mkdir -p "$1"
cd "$1"
w() { printf '%b' "$2" >"$1"; }
w 01-plain.ly 'mutopiacomposer = "Bad1"\n'
w 02-hash.ly 'mutopiacomposer = #"Bad2"\n'
w 03-good.ly '  mutopiacomposer = "Good"\n  mutopiacomposer=#"Good"\n'
w 04-linecomment.ly '% mutopiacomposer = "NoC1"\n  mutopiacomposer = "Good" % mutopiacomposer = "NoC2"\n'
w 05-blockinline.ly '%{ mutopiacomposer = "NoB1" %} mutopiacomposer = "Bad5"\n'
w 06-blockmulti.ly '%{\nmutopiacomposer = "NoB2"\n  x %} mutopiacomposer = "Bad6"\nmutopiacomposer = "Bad6b"\n'
w 07-unterminated.ly '%{\nmutopiacomposer = "NoB3"\n'
w 07b-afterunterminated.ly 'mutopiacomposer = "Bad7b"\n'
w 08-twoonline.ly '\\header { mutopiacomposer = "Bad8a" mutopiacomposer = "Bad8b" }\n'
w 09-brace.ly '\\header{mutopiacomposer="Bad9"}\n'
w 10-pctstring.ly 'subtitle = "100%" mutopiacomposer = "Hidden10"\n'
w 11-pctbrace.ly 'subtitle = "a %{ b" \nmutopiacomposer = "Hidden11"\n x = "%}" mutopiacomposer = "Bad11"\n'
w 12-empty.ly 'mutopiacomposer = ""\n'
w 13-spaces.ly 'mutopiacomposer   =   "Bad 13 "\n'
w 14-tab.ly '\tmutopiacomposer\t=\t"Bad14"\n'
w 15-prefix.ly 'xmutopiacomposer = "NoP15"\nmymutopiacomposer = "NoP15b"\n'
w 16-nextline.ly 'mutopiacomposer =\n  "Missed16"\n'
w 17-crlf.ly 'mutopiacomposer = "Bad17"\r\n'
w 18-pctpct.ly '%%{ mutopiacomposer = "NoC18"\nmutopiacomposer = "Bad18"\n'
w 19-blockclose-same.ly '%{%}mutopiacomposer = "Bad19"\n'
w 20-scheme.ly '#(define x 1) ; mutopiacomposer = "Scheme20"\n'
w 21-markup.ly 'mutopiacomposer = \\markup "Missed21"\n'
w 22-escaped.ly 'mutopiacomposer = "Ba\\"d22"\n'
w 23-utf8.ly 'mutopiacomposer = "Dvořák"\n'
w 24-capital.ly 'mutopiaComposer = "Missed24"\n'
w 25-nested.ly 'a %{ b %{ c %} mutopiacomposer = "Bad25" %}\n'
w 26-hashspace.ly 'mutopiacomposer = # "Missed26"\n'
w 27-afterquote.ly 'title = "x"mutopiacomposer = "Missed27"\n'
mkdir -p 'sub dir/n'
w 'sub dir/n/28 spaced.ly' 'mutopiacomposer = "Bad28"\n'
w 29-empty-file.ly ''
w 30-trailingblock.ly 'mutopiacomposer = "Bad30" %{\nmutopiacomposer = "NoB30"\n%}\n'
