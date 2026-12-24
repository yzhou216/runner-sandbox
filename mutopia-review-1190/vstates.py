# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: vstates.py STATES.json VARIANTS.tsv > VSTATES.json
#
# Writes the states of a variant round: for each piece of VARIANTS.tsv,
# its head state, as a base, and each variant, whose line holds a name, a
# piece, and the state its patch in patches/NAME.patch applies to, with
# that state as parent.
import sys
import json

states = {s["state"]: s for s in json.load(open(sys.argv[1]))}
out, seen = [], set()
for line in open(sys.argv[2]):
    if not line.strip() or line.startswith("#"):
        continue
    name, piece, on = line.rstrip("\n").split("\t")[:3]
    base = states[on]
    if on not in seen:
        seen.add(on)
        out.append(dict(state=on, sha=base["sha"], piece=piece, kind="base", parent="", patch="", head=True))
    out.append(dict(state=name, sha=base["sha"], piece=piece, kind="variant", parent=on,
                    patch=f"patches/{name}.patch", head=False))
json.dump(out, sys.stdout, indent=1)
