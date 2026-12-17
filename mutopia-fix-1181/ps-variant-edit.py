# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: python3 -I ps-variant-edit.py EDIT DIR
#
# Applies one edit to the old-syntax files of PS-chopin-25-02 in DIR.
# EDIT is FILE=VALUE,...: in each named file (a4w, lw, a4i, li), remove the
# \overrideProperty of line-break-system-details whose only entry is
# Y-offset VALUE (the line with \overrideProperty, kept if it also holds
# \break, and the alist line).  Fails unless exactly one matches.
import re, sys
names = {"a4w": "a4-chopin-25-02-wfp.ly", "lw": "letter-chopin-25-02-wfp.ly",
         "a4i": "a4-PS-chopin-25-02-i.ly", "li": "letter-PS-chopin-25-02-i.ly"}
edit, d = sys.argv[1], sys.argv[2]
for item in edit.split(","):
    key, value = item.split("=")
    path = f"{d}/{names[key]}"
    data = open(path, "rb").read()
    pat = re.compile(
        rb"^([ \t]*(?:\\break)?)\\overrideProperty #\"Score\.NonMusicalPaperColumn\" #'line-break-system-details[ \t]*\n"
        rb"[ \t]*#'\(\(Y-offset \. " + re.escape(value.encode()) + rb"\)\)[^\n]*\n", re.M)
    def repl(m):
        return m.group(1) + b"\n" if m.group(1).strip() else b""
    data, n = pat.subn(repl, data)
    if n != 1:
        sys.exit(f"{path}: Y-offset {value} matched {n} times")
    open(path, "wb").write(data)
    print(f"{path}: removed Y-offset {value}")
