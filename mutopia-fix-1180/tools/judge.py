# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Pages of gaps.py output with a gap below its natural value: between
# systems, the basic-distance of system-system-spacing minus the half
# heights of the two staves; inside a system, that of the spacing between
# the two staves.  Natural values in staff spaces of the largest staff.
import sys, re
TOL = 0.05
# name pattern: (between, {staves per system: [natural gap per position or None]})
NAT = [
    (r"HWV370-score", 8.41, {3: [5.41, 5.0]}),
    (r"HWV370-violin", 8.0, {}),
    (r"horetzky", 4.0, {}),
    (r"Fantasia", 8.0, {4: [5.0, 6.5, 5.0]}),
    (r"MF17-ArieScore", 8.0, {}),
    (r"magicflute.*:(?!MF17)", 8.0, {}),
    (r"pictures", 8.0, {2: [5.0], 3: [None, 5.0]}),
    (r"rach-prelude", 8.0, {2: [7.0]}),
    (r"Erlkoenig", 8.0, {3: [None, 5.0], 2: [5.0]}),
    (r"claro", 8.0, {}),
    (r"Titelouze", 7.93, {2: [5.0]}),
    (r"Veni", 8.0, {2: [5.0]}),
    (r"Traviata", 8.0, {2: [5.0]}),
]
cur = None
for line in open(sys.argv[1]):
    line = line.rstrip("\n")
    if not line.startswith("  p"):
        if re.match(r"^\S.*: \d+ pages", line):
            cur = line
            name = line.split(":")[0] + ":" + line.split(":")[1]
            conf = next(((b, w) for pat, b, w in NAT if re.search(pat, line)), (8.0, {}))
            print(line)
        continue
    m = re.match(r"  (p\d+): ss=(\S+) systems=(\d+) staves=(\S+) top=(\S+) bottom=(\S+) \| within \[(.*)\] \| between \[(.*)\]", line)
    p, ss, n, staves, top, bottom, within, between = m.groups()
    bn, wn = conf
    bad = []
    for b in between.split():
        if float(b) < bn - TOL:
            bad.append(f"between {b} < {bn}")
    for sysw in within.split("|"):
        vals = sysw.split()
        nat = wn.get(len(vals) + 1)
        if not nat:
            continue
        for v, nv in zip(vals, nat):
            if nv is not None and float(v) < nv - TOL:
                bad.append(f"within {v} < {nv}")
    if bad:
        print(f"  COMPRESSED {p} systems={n} staves={staves}: " + "; ".join(sorted(set(bad), key=bad.index)))
        print("     " + line.split("|", 1)[1])
