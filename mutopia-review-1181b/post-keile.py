# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: post-keile.py FILE...
#
# Makes the hand edits of ebc193e9c in the voice keile of the converted
# files of PS-chopin-25-02: s^\deprecatedcresc and s^\deprecateddim of bars
# 18 and 19 become s^\cresc and s^\dim, and \crescHairpin goes on a line of
# its own before the line of bar 41 and before the line of the crescendo of
# bar 49, the same musical moments as in the update.
import re, sys
for path in sys.argv[1:]:
    lines = open(path, encoding="utf-8").read().split("\n")
    start = next(i for i, l in enumerate(lines) if l.startswith("keile = "))
    end = next(i for i in range(start + 1, len(lines)) if lines[i].startswith("}"))
    n = {"cresc": 0, "dim": 0, "41": 0, "49": 0}
    out = []
    for i, l in enumerate(lines):
        if start < i < end:
            if "s^\\deprecatedcresc" in l:
                l = l.replace("s^\\deprecatedcresc", "s^\\cresc"); n["cresc"] += 1
            if "s^\\deprecateddim" in l:
                l = l.replace("s^\\deprecateddim", "s^\\dim"); n["dim"] += 1
            if re.search(r"% Takt 41\s*$", l):
                out.append("    \\crescHairpin"); n["41"] += 1
            if re.search(r"s\^\\< s +s s s +% Takt 49\s*$", l):
                out.append("    \\crescHairpin"); n["49"] += 1
        out.append(l)
    if n != {"cresc": 1, "dim": 1, "41": 1, "49": 1}:
        sys.exit(f"{path}: edits {n}")
    open(path, "w", encoding="utf-8").write("\n".join(out))
    print(path, n)
