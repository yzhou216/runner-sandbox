# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: mkstates.py BASE COMMIT-FILES VARIANTS.tsv >states.json
#
# COMMIT-FILES has one line per commit of the pull request, oldest first:
# the SHA and one path that it changes.  Writes each piece at BASE and at
# each commit that changes it, and the variants of VARIANTS.tsv (name,
# state it applies to, patch), all with point-and-click.
import json
import sys

PIECES = {
    "HandelGF/HWV370/hwv370": "hwv",
    "HoretzkyF/horetzky3": "hor3",
    "HoretzkyF/horetzky56": "hor56",
    "MozartWA/KV594/Fantasia": "fan",
    "MozartWA/KV620/magicflute-17-aria": "mf",
    "MussorgskyM/pictures-at-an-exhibition": "pict",
    "RachmaninoffS/O23/rach-prelude23-05": "rach",
    "SchubertF/D328/Erlkoenig_alt": "erl",
    "TarregaF/claro-de-luna": "claro",
    "TitelouzeJ/Titelouze-Conditor_alme_siderum-1er_verset": "cond",
    "TitelouzeJ/Veni_Creator-1er_verset": "veni",
    "VerdiG/Traviata_13": "trav",
}


def piece_of(path):
    p = path.removeprefix("ftp/")
    for k in PIECES:
        if p.startswith(k + "/"):
            return k
    raise SystemExit(f"no piece for {path}")


def main():
    base, cf, vf = sys.argv[1:4]
    states, last, n, bysha = [], {}, {}, {}
    for line in open(cf):
        sha, path = line.split()
        piece = piece_of(path)
        short = PIECES[piece]
        if piece not in last:
            st = dict(state=f"{short}-0", sha=base, piece=piece, kind="base", parent="", patch="", head=False)
            states.append(st)
            last[piece] = st
            n[piece] = 0
        n[piece] += 1
        st = dict(state=f"{short}-{n[piece]}-{sha[:7]}", sha=sha, piece=piece, kind="commit",
                  parent=last[piece]["state"], patch="", head=False)
        states.append(st)
        last[piece] = st
        bysha[sha[:9]] = st
    for st in last.values():
        st["head"] = True
    byname = {s["state"]: s for s in states}
    for line in open(vf):
        if not line.strip() or line.startswith("#"):
            continue
        name, on, patch, parent = (line.rstrip("\n").split("\t") + [""])[:4]
        b = byname[on]
        states.append(dict(state=name, sha=b["sha"], piece=b["piece"], kind="variant",
                           parent=parent or on, patch=patch, head=False))
        byname[name] = states[-1]
    json.dump(states, sys.stdout, indent=1)
    print()


if __name__ == "__main__":
    main()
