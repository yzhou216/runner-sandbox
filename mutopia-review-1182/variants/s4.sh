#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Sym9: s3, and no overrides in commonConductor
set -o errexit -o nounset -o pipefail
bash "$(dirname -- "$0")/s3.sh"
perl -0pi -e 's{(commonConductor = \{)(.*?)(\n\})}{ my ($a,$b,$c)=($1,$2,$3); $b =~ s/\n[ \t]*(?:\\tag #.\w+ )?(?:\\once\s*)?\\override\s+[\w.-]+\s*=\s*(?:#.\([^)]*\)|\S+)//g; "$a$b$c" }se' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
awk '/^commonConductor = \{/,/^\}/' ftp/DvorakA/O95/Sym9/Sym9-lys/header.ily
