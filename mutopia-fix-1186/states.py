# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: states.py COMMIT-PIECE.txt BASE VARIANTS.tsv > states.json
#
# Writes the states of the run: for each piece, the base and each commit
# that changes it, each with the previous state of the piece as parent,
# then the variants of VARIANTS.tsv, whose lines hold a name, a piece, the
# state or commit it applies its patch to, and the state it compares with.
import sys
import json
import collections

cp, base, variants = sys.argv[1], sys.argv[2], sys.argv[3]
by_piece = collections.OrderedDict()
for line in open(cp):
    if line.strip():
        c, p = line.split()
        by_piece.setdefault(p, []).append(c)
states = []
sha_of = {}
for p, cs in by_piece.items():
    short = p.split("/")[-1]
    prev = f"{short}-0-{base[:7]}"
    states.append(dict(state=prev, sha=base, piece=p, kind="base", parent="", patch="", head=False))
    sha_of[prev] = base
    for i, c in enumerate(cs, 1):
        st = f"{short}-{i}-{c[:7]}"
        states.append(dict(state=st, sha=c, piece=p, kind="commit", parent=prev, patch="",
                           head=(i == len(cs))))
        sha_of[st] = c
        prev = st
for line in open(variants):
    if not line.strip() or line.startswith("#"):
        continue
    name, piece, on, parent = line.rstrip("\n").split("\t")
    states.append(dict(state=name, sha=sha_of.get(on, on), piece=piece, kind="variant", parent=parent,
                       patch=f"patches/{name}.patch", head=False))
json.dump(states, sys.stdout, indent=1)
