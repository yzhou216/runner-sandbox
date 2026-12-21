# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Accidental contacts whose linked note carries a forced or cautionary accidental
import sys, re, os, collections
exec(open(sys.argv[1]).read().split("rows = collections")[0])
src = open(sys.argv[2]).read().split("APP = re.compile")[0].split("roots = sys.argv[2].split(\":\")")[1]
roots = sys.argv[3].split(":")
exec("roots = " + repr(roots) + "\n" + src)
NOTE = re.compile(r"[a-g](?:is|es|s|isis|eses|d|b|sharp|flat)*[',]*[!?]|(?:do|re|mi|fa|sol|la|si)(?:d|b|dd|bb|s|x)?[',]*[!?]")
out = collections.Counter(); ex = {}
for path in sys.argv[4:]:
    rotated = "rot" in path
    for line in open(path):
        c = line.rstrip("\n").split("\t")
        pdf = c[0].split("/")[-1]
        if not rotated and any(pdf.startswith(x) for x in LANDSCAPE): continue
        if "accidentals." not in c[5] or "figbass" in c[5]: continue
        refs = c[6].split() if len(c) > 6 else []
        for ref in refs:
            m = re.match(r"(.*):(\d+):(\d+)$", ref)
            if not m: continue
            p = resolve(m.group(1))
            if not p: continue
            ls = lines_of(p); n = int(m.group(2)); col = int(m.group(3))
            if not (0 < n <= len(ls)): continue
            l = ls[n - 1]
            tok = l[col:col + 14]
            if NOTE.search(tok):
                key = (pdf, os.path.relpath(p).split("/")[-1], n, col, tok, c[2])
                out[key] += 1
                ex[key] = (c[1], c[3], l.strip()[:100])
for k in sorted(out):
    print(k[0], f"{k[1]}:{k[2]}:{k[3]}", repr(k[4]), k[5], "x%d" % out[k], ex[k][0], "area", ex[k][1], "|", ex[k][2])
