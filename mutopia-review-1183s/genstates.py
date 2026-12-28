# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: genstates.py REPO OUT.json
#
# Writes the matrix of the engrave jobs: for each piece of #1183, the
# base, every commit of the range that changes the piece, and the
# variants, each as "LABEL SHA CMD" with CMD a base64-encoded Bash snippet
# or "-".
import base64
import json
import subprocess
import sys

repo, out = sys.argv[1], sys.argv[2]


def sha(rev):
    return subprocess.check_output(["git", "-C", repo, "rev-parse", rev], text=True).strip()


BASE = "1b772e632"
K = "ftp/MozartWA/KV130/k130/k130-lys/"
N3 = "ftp/HaydnFJ/O76/op76-n3/op76-n3-lys/"
pieces = {
    "MozartWA/KV130/k130": ["9224334b2", "82c9ab345", "b552b0e73", "8133c00f1", "eba326153", "931998d0a",
                            "95c441778", "bd55c1383", "c42ac93be", "463ba2793", "0244431b4"],
    "HandelGF/hallelujah": ["b73d1b37b", "578b7807a", "3f4cc5a86", "28baf950d"],
    "HaydnFJ/O76/op76-n1": ["cb84d440c", "6e6aa2b7a", "8f426f423", "d4bf05edc", "df1fe3f6d"],
    "HaydnFJ/O76/op76-n2": ["6e6aa2b7a", "727217549", "2a350e367"],
    "HaydnFJ/O76/op76-n3": ["6e6aa2b7a", "73bbb631a", "a83e84d11"],
    "HaydnFJ/O76/op76-n4": ["6e6aa2b7a", "683b0d4ee"],
    "HaydnFJ/O76/op76-n5": ["6e6aa2b7a", "c288acd9c", "d057cd6f6", "4d09fb71e"],
    "HaydnFJ/O76/op76-n6": ["6e6aa2b7a", "1d3276d8e", "721f7669c"],
    "VivaldiA/O3/vivaldi-o3": ["aea2374c3", "39f4e4a77", "9c0529319"],
}
states = {p: [("base", sha(BASE), "-")] + [(c, sha(c), "-") for c in cs] for p, cs in pieces.items()}


def var(piece, label, at, script):
    states[piece].append((label, sha(at), base64.b64encode(script.encode()).decode()))


var("MozartWA/KV130/k130", "k130-nocresc", "9224334b2",
    "sed --in-place 's/\\\\deprecatedcresc//' " + " ".join(K + f for f in
                                                          ("violin1-i.ly", "violin2-i.ly", "violin1-iii.ly", "violin2-iii.ly")) + "\n")
var("MozartWA/KV130/k130", "k130-cresc", "b552b0e73", f"""
sed --in-place 's/\\\\LowerText <>\\\\cresc a4:16 bes8:/\\\\LowerText a4:16 <>\\\\cresc bes8:/' {K}violin1-i.ly
sed --in-place 's/c8( b) <>\\\\cresc c( b) c( b)/c8( b) c( <>\\\\cresc b) c( b)/' {K}violin1-iii.ly
sed --in-place "s/<>\\\\\\\\cresc f'4: g8:/f'4: <>\\\\\\\\cresc g8:/" {K}violin2-i.ly
sed --in-place 's/es8( d) <>\\\\cresc es( d)/es8( d) es( <>\\\\cresc d)/' {K}violin2-iii.ly
""")
var("HaydnFJ/O76/op76-n1", "n1-deprecated", "8f426f423",
    "sed --in-place 's/| \\\\tuplet 3\\/2 { g\\[\\\\cresc bes d\\]/| \\\\deprecatedcresc \\\\tuplet 3\\/2 { g[ bes d]/' "
    "ftp/HaydnFJ/O76/op76-n1/op76-n1-lys/iv-violoncello.ily\n")
BRK = {"ii-viola.ily": (32, 41, 70, 99), "ii-violin1.ily": (34, 63, 91, 115),
       "ii-violin2.ily": (34, 63, 92, 121), "ii-violoncello.ily": (32, 41, 70, 93)}


def nobreak(positions):
    return "".join(f"sed --in-place '{lines[k - 1]}s/ \\\\break$//' {N3}{f}\n"
                   for f, lines in BRK.items() for k in positions)


for k in (1, 2, 4):
    var("HaydnFJ/O76/op76-n3", f"n3p-b{k}", "6e6aa2b7a", nobreak([k]))
for ks in ((1,), (2,), (4,), (1, 2, 4)):
    var("HaydnFJ/O76/op76-n3", "n3c-b" + "".join(map(str, ks)), "73bbb631a", nobreak(ks))

jobs = []
for p, st in states.items():
    n = 1 if "vivaldi" in p else 3 if "k130" in p else 4
    for i in range(0, len(st), n):
        chunk = st[i:i + n]
        jobs.append({"job": f"{p.split('/')[-1]}-{i // n}", "piece": p,
                     "states": "\n".join(" ".join(s) for s in chunk)})
json.dump(jobs, open(out, "w"), indent=0)
print(len(jobs), "jobs", sum(len(s) for s in states.values()), "states")
