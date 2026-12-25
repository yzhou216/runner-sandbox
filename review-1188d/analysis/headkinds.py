# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
import json, sys, glob, math, collections, os
sys.path.insert(0, os.path.dirname(sys.argv[0]))
from compare import NORMAL
def third_or_unison(s, c):
    if (c["a"], c["b"]) != ("NoteHead", "NoteHead"):
        return False
    hs = sorted(s["heads"][c["page"] - 1], key=lambda h: math.hypot(h[1] - c["x"], h[2] - c["y"]))[:2]
    dx = abs(hs[0][1] - hs[1][1]); dy = abs(hs[0][2] - hs[1][2]); ss = 3.487 if "Hippolyte" in s.get("_f", "") or "DavidEtJonathas.scan" in s.get("_f", "") else 4.483
    return dx < 0.05 and (dy < 0.05 or abs(dy / ss - 1) < 0.02)
for f in sys.argv[1:]:
    s = json.load(open(f)); s["_f"] = f
    cs = [c for c in s["contacts"] if (c["a"], c["b"]) not in NORMAL and not third_or_unison(s, c)]
    k = collections.Counter(c["a"] + "/" + c["b"] for c in cs)
    near = collections.Counter(n["a"] + "/" + n["b"] for n in s["near"] if (n["a"], n["b"]) not in NORMAL)
    nearp = [(n["page"], n["a"], n["b"], n["d"]) for n in s["near"] if (n["a"], n["b"]) not in NORMAL]
    print(f.split("/o/")[1], "total", len(cs), dict(k.most_common()))
    print("   near<0.01:", nearp[:20])
