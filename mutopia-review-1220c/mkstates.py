# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: mkstates.py > states.json
#
# Writes the states of the review of pull request 1220: the base and each
# commit of each piece, the pieces that first engrave with #1180 and #1185
# at the heads of those branches, and the variants of patches/.
import json
import sys

BASE = "5fa3f06f7b7c392a904b76f57d8ed23f39b15d48"
HEAD = "db7caf74b65db81240a3546c6f72ad9f53e6b039"
O2 = "a4bde0a203c6360a1b9486a9e88b8c51ef4c7f00"
PITCH = "100f18c719dd2ef62fc9a62ef6a0d9d72eb2ee90"
PIECES = [
    ("glad", "SousaJP/TheGladiator", ["0e88bd6b30279fc8dd0ee3b8eec2b7f124a30f96"]),
    ("eagle", "SousaJP/TheInvincibleEagle", ["0e88bd6b30279fc8dd0ee3b8eec2b7f124a30f96"]),
    ("bell", "SousaJP/TheLibertyBell", ["0e88bd6b30279fc8dd0ee3b8eec2b7f124a30f96"]),
    ("hrn3", "MozartWA/KV447/mozart-hrn-3", ["446ae974e4f2d696ed9ad7983580cafb21757212"]),
    ("romanze", "SchumannR/O28/romanze-op28-2", ["8ddc5aa2d52ec65ecbc2e383fa9215f4034b5103"]),
    ("rialto", "GershwinG/rialto_ripples", ["571d107938b066f39ffc2e811cad61343950a788",
                                            "c6142d952728e556cc6ad822a76158f3a2085069"]),
    ("autumn", "VivaldiA/O8/autumn", ["168855cb14c5b0b72055d333df2de3957263dc56",
                                      "383d840066c442833b75ae67b410f6028d829552",
                                      "da307adc7181be785410fde43faab0aaa954a175",
                                      "c2e5efae158f87f17a896568dbe6753420bd3e34"]),
    ("kv594", "MozartWA/KV594/Fantasia", ["6bea16b4e6b997b5bfd49f4e7797462cb21dddf6"]),
    ("remix", "SzervacA/REMIX_AE_I", ["db7caf74b65db81240a3546c6f72ad9f53e6b039"]),
]
PARENT = {"kv594": "c2e5efae158f87f17a896568dbe6753420bd3e34",
          "remix": "6bea16b4e6b997b5bfd49f4e7797462cb21dddf6"}
states = []
for short, piece, cs in PIECES:
    p = PARENT.get(short, BASE)
    prev = f"{short}-p"
    states.append(dict(state=prev, sha=p, piece=piece, kind="base", parent="", patch="", head=False))
    for i, c in enumerate(cs, 1):
        st = f"{short}-c{i}"
        states.append(dict(state=st, sha=c, piece=piece, kind="commit", parent=prev, patch="",
                           head=(i == len(cs))))
        prev = st
# With the later fix pull requests: the head of each branch, and the same
# with the commit of this pull request reverted
states += [
    dict(state="kv594-o2-p", sha=O2, piece="MozartWA/KV594/Fantasia", kind="base", parent="",
         patch="patches/kv594-p1180.patch", head=False),
    dict(state="kv594-o2", sha=O2, piece="MozartWA/KV594/Fantasia", kind="commit", parent="kv594-o2-p",
         patch="", head=True),
    dict(state="remix-pitch-p", sha=PITCH, piece="SzervacA/REMIX_AE_I", kind="base", parent="",
         patch="patches/remix-p1185.patch", head=False),
    dict(state="remix-pitch", sha=PITCH, piece="SzervacA/REMIX_AE_I", kind="commit", parent="remix-pitch-p",
         patch="", head=True),
]
VARIANTS = {
    "rialto": ["rv-stemdown", "rv-b1", "rv-b3", "rv-shift", "rv-g2stem", "rv-g1neutral", "rv-bnpad",
               "rv-g2a", "rv-g2b"],
    "autumn": ["av-rb", "av-stem", "av-beam", "av-1v", "av-3v", "av-3sd", "av-kil", "av-osp", "av-tr"],
}
for short, names in VARIANTS.items():
    piece = next(p for s, p, _ in PIECES if s == short)
    head = f"{short}-c{len(next(c for s, _, c in PIECES if s == short))}"
    for n in names:
        states.append(dict(state=n, sha=HEAD, piece=piece, kind="variant", parent=head,
                           patch=f"patches/{n}.patch", head=False))
json.dump(states, sys.stdout, indent=1)
