# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: split-post.py IN.diff OUT.diff
#
# Writes the hunks of a unified diff that do not touch the voice keile of
# PS-chopin-25-02 (bars 18, 19, 41, and 49), whose context differs
# between the states; post-keile.py makes those edits.
import re, sys
text = open(sys.argv[1]).read()
out = []
for part in re.split(r"(?m)^(?=--- )", text):
    if not part.strip():
        continue
    head, *hunks = re.split(r"(?m)^(?=@@ )", part)
    keep = [h for h in hunks if not re.search(r"deprecatedcresc|deprecateddim|crescHairpin", h)]
    out.append(head + "".join(keep))
open(sys.argv[2], "w").write("".join(out))
