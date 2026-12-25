#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: mkcases.sh DIR
#
# Writes the case files for the awk program of the check of
# MutopiaProject#1218 into DIR, one file per case, named by the key that
# the case would read and whether the check should read it.
set -o errexit -o nounset -o pipefail
dir=${1:?usage: mkcases.sh DIR}
# BSD mkdir of macOS has no --parents
mkdir -p -- "$dir"
w() { printf "$2" >"$dir/$1.ly"; }
w c01-plain 'mutopiacomposer = "K01"\n'
w c02-hash 'mutopiacomposer = #"K02"\n'
w c03-tabs '\t mutopiacomposer\t=\t"K03"\n'
w c04-brace '\\header{mutopiacomposer = "K04"}\n'
w c05-linecomment '%% mutopiacomposer = "K05no"\ntitle = "x" %% mutopiacomposer = "K05bno"\n'
w c06-blockline '%%{ mutopiacomposer = "K06no" %%}\n%%{ c %%} mutopiacomposer = "K06b"\n%%{ c %%}mutopiacomposer = "K06c"\n'
w c07-blockmulti '%%{\nmutopiacomposer = "K07no"\n%%} mutopiacomposer = "K07b"\n'
w c08a-unclosed '%%{ unclosed\n'
w c08b-afterunclosed 'mutopiacomposer = "K08"\n'
w c09-doublepercent '%%%%{ mutopiacomposer = "K09no"\nmutopiacomposer = "K09b"\n'
w c10-crlf 'mutopiacomposer = "K10"\r\n'
w c11-empty 'mutopiacomposer = ""\n'
w c12-two 'mutopiacomposer = "K12a" mutopiacomposer = "K12b"\n'
w c13-glued 'title = "x"mutopiacomposer = "K13no"\n'
w c14-valuenext 'mutopiacomposer =\n"K14no"\n'
w c15-eqnext 'mutopiacomposer\n= "K15no"\n'
w c16-variable 'mutopiacomposer = \\k\n'
w c17-percentstring 'subtitle = "100%%" mutopiacomposer = "K17no"\n'
w c18-blockstring 'subtitle = "a%%{b"\nmutopiacomposer = "K18no"\n%%}\nmutopiacomposer = "K18b"\n'
w c19-scheme '#(define x 1) ; mutopiacomposer = "K19"\n#(begin\n  ; mutopiacomposer = "K19b"\n  #t)\n'
w c20-gluedhash 'mutopiacomposer = #"K20a"mutopiacomposer = "K20bno"\n'
w c21-names 'mutopiacomposerX = "K21no"\nxmutopiacomposer = "K21bno"\n'
w c22-utf8 'mutopiacomposer = "Dvo\xc5\x99\xc3\xa1k"\n'
w c23-percentkey 'mutopiacomposer = "a%%b"\n'
w c24-trailing 'mutopiacomposer = "K24" %% c\n'
w c25-reopen '%%{ a %%} mutopiacomposer = "K25" %%{ b %%}\n'
w c26-nospace '{mutopiacomposer="K26"}\n'
w c27-blockbetween 'mutopiacomposer %%{ c %%} = #"K27"\n'
w c28-spacekey 'mutopiacomposer = "No Such Key"\n'
w c29-tabbetween 'title = "x"\tmutopiacomposer = "K29"\n'
w c30-hashspace 'mutopiacomposer = # "K30no"\n'
