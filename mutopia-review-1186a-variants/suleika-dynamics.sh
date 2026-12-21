#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Deletes the Dynamics context that Suleika-2 defines for 2.11 and the
# \accepts that puts it into the PianoStaff, so that 2.26 engraves the
# dynamics between the piano staves in its own Dynamics context.
set -o errexit -o nounset -o pipefail
piece=SchubertF/D717/SchubertF-D717-Suleika-2
python3 -I - "ftp/$piece/SchubertF-D717-Suleika-2.ly" <<'PY'
import re, sys
path = sys.argv[1]
text = open(path, encoding="utf-8-sig").read()
bom = open(path, "rb").read().startswith(b"\xef\xbb\xbf")
pat = re.compile(r'\n    \\context \{\n      \\type "Engraver_group"\n      \\name Dynamics\n.*?\n    \}\n    \\context \{\n      \\PianoStaff\n      \\accepts Dynamics\n    \}', re.S)
text, n = pat.subn("", text)
assert n == 1, n
open(path, "w", encoding="utf-8-sig" if bom else "utf-8").write(text)
PY
git diff -- "ftp/$piece"
printf '%s\n' "$piece" >../pieces.txt
