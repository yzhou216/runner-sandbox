# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: gen.py REPO OUTDIR
# Writes OUTDIR/states.json and OUTDIR/variants/*.diff for the review of #1178.
import sys, os, re, json, subprocess, difflib

repo, out = sys.argv[1], sys.argv[2]
os.makedirs(os.path.join(out, "variants"), exist_ok=True)
C = dict(
    base="250796c1dda3ff75822683843c69a4cc5ff4e50d",
    u="508c0fca107b2d8f38b9d76236cc3072edd9316d",
    t="e84b64614f3a51c54d3710523a1d5bbc390e4635",
    c6="7d13a9a5a585c6afc9e6eb89a1476078ef383cad",
    l10="eed0a567fa2495e073b46bd560a495341383f0aa",
    l14="fcc24fe7a56ba7a368269a8b632bd2f7d7706db0",
    l21="1554b8080e48bf1abccbe612184a211ba9094449",
    l23="773621449cd5ab5abc84652e727872126d470539",
    o163="4825e4d307e12cd61ba9bcfcdf5272176ba6c793",
    kv="c2acfd8f88ed448bcd3ef4756d13db1bed128005",
)
pieces = [l.strip() for l in open(os.path.join(os.path.dirname(__file__), "pieces.txt")) if l.strip()]
short = lambda p: re.sub(r"^.*/", "", p).replace("diabeli.", "d").replace("beethoven_rondo_", "").replace("MozartHornConcerto", "kvhc")


def git(*a):
    return subprocess.run(["git", "-C", repo, *a], check=True, capture_output=True, text=True).stdout


def touched(sha, piece):
    return bool(git("diff", "--name-only", f"{sha}^", sha, "--", f"ftp/{piece}").strip())


states = []
heads = {}
for p in pieces:
    s = short(p)
    st = dict(state=f"{s}-0", sha=C["base"], piece=p, kind="base", parent="", patch="", head=False, pnc=False)
    states.append(st)
    prev = st
    n = 0
    for k in ("u", "t", "c6", "l10", "l14", "l21", "l23", "o163", "kv"):
        if touched(C[k], p):
            n += 1
            st = dict(state=f"{s}-{n}-{C[k][:7]}", sha=C[k], piece=p, kind="commit", parent=prev["state"], patch="", head=False, pnc=False)
            states.append(st)
            prev = st
    prev["head"] = True
    heads[p] = prev

# Variants: name, commit key, piece, file under the piece, list of deletions.
# A deletion is a regex of lines to delete, or (start, end) regexes of a block.
O149 = "DiabelliA/O149"
def d149(p):
    return f"{O149}/{p}", f"{p}.ly"
MSP = r"^\s*markup-system-spacing #'padding"
SGP = r"StaffGrouper #'staff-staff-spacing #'padding"
SGD = r"StaffGrouper #'staff-staff-spacing #'basic-distance"
SBD = r"base-shortest-duration"
PB = r"^\s*\\pageBreak\s*$"
RB = r"^\s*ragged-bottom = ##t"
OTT = r"OttavaBracket\s+#'padding"
MSPB = (r"^\s*markup-system-spacing =", r"stretchability")
SSPB = (r"^\s*system-system-spacing =", r"stretchability")
TM = r"^\s*top-margin ="
V = []
for p, key, items in (
    ("op149-10", "c6", dict(msp=[MSP], sgp=[SGP], sbd=[SBD], pb=[PB], rb=[RB])),
    ("op149-14", "l10", dict(msp=[MSP], sgp=[SGP], sbd=[SBD], pb=[PB], rb=[RB])),
    ("op149-21", "l14", dict(sgp=[SGP], ott=[OTT])),
    ("diabeli.op149.1", "u", dict(sgd=[SGD], sgp=[SGP], ssp=[SSPB], msp=[MSPB], tm=[TM], pb=[PB], ott=[OTT])),
    ("diabeli.op149.2", "u", dict(sgd=[SGD], sgp=[SGP], ssp=[SSPB], msp=[MSPB], tm=[TM], pb=[PB], ott=[OTT])),
    ("op149-3", "u", dict(sgd=[SGD], sgp=[SGP], ssp=[SSPB], msp=[MSPB], tm=[TM], ott=[OTT])),
    ("op149-4", "u", dict(sgd=[SGD], ssp=[SSPB], msp=[MSPB], tm=[TM], pb=[PB], ott=[OTT])),
    ("op149-20", "u", dict(sgd=[SGD], sgp=[SGP], msp=[MSP], sbd=[SBD], ott=[OTT])),
    ("op149-23", "u", dict(sgd=[SGD], sgp=[SGP], msp=[MSP], bm=[r"^\s*bottom-margin = 1"], ott=[OTT])),
    ("op149-7", "u", dict(sgp=[SGP], msp=[MSP], ott=[OTT])),
    ("op149-16", "u", dict(sgp=[SGP], msp=[MSP], ott=[OTT])),
    ("op149-17", "u", dict(sgp=[SGP], msp=[MSP], ott=[OTT])),
    ("op149-22", "u", dict(sgp=[SGP], msp=[MSP], ott=[OTT])),
    ("op149-25", "u", dict(sgp=[SGP], msp=[MSP], ott=[OTT])),
):
    piece, f = d149(p)
    for name, dels in items.items():
        V.append((f"{short(piece)}-{name}", key, piece, [(f, dels)]))
for p in ("s1-1", "s1-2"):
    piece = f"DiabelliA/O163/diabeli.op163.{p}"
    f = f"diabeli.op163.{p}.ly"
    V.append((f"{short(piece)}-bb", "o163", piece, [(f, [r"^\s*breakbefore = ##t"])]))
    V.append((f"{short(piece)}-ott", "o163", piece, [(f, [OTT])]))
op129 = "BeethovenLv/O129/beethoven_rondo_op129"
m129 = "beethoven_rondo_op129-lys/beethoven_rondo_op129.ly"
d129 = "beethoven_rondo_op129-lys/defs.ly"
PAPER129 = (r"^\\paper \{", r"^\}")
V += [
    ("op129-ssd", "u", op129, [(m129, [r"^\s*system-system-spacing.basic-distance"])]),
    ("op129-size", "u", op129, [(m129, [r"^#\(set-global-staff-size 16\)"])]),
    ("op129-paper", "u", op129, [(m129, [PAPER129])]),
    ("op129-min", "u", op129, [(m129, [r"staff-staff-spacing.minimum-distance = #12"])]),
    ("op129-all", "u", op129, [(m129, [PAPER129, r"^#\(set-global-staff-size 16\)", r"RehearsalMark\.(padding|self-alignment)",
                                       r"staff-staff-spacing.minimum-distance = #12", r"RemoveEmptyStaves"]),
                               (d129, [r"^posHairpinA =", r"^posBeamA ="]),
                               ("beethoven_rondo_op129-lys/pD.ly", [])]),
]
kv447 = "MozartWA/KV447/MozartHornConcerto3"
kv495 = "MozartWA/KV495/MozartHornConcerto4"
V += [
    ("kvhc3-si", "t", kv447, [("MozartHornConcerto3-lys/score.ly", [r"short-indent = 5"])]),
    ("kvhc3-size", "t", kv447, [("MozartHornConcerto3-lys/score.ly", [r"^#\(set-global-staff-size 16\)"])]),
    ("kvhc3-rlb", "t", kv447, [("MozartHornConcerto3-lys/defs.ily", [r"ragged-last-bottom = ##f"])]),
]
for key, tag in (("o163", "p"), ("kv", "h")):
    V += [
        (f"kvhc4{tag}-rlb", key, kv495, [("MozartHornConcerto4-lys/Score.ly", [r"ragged-last-bottom = ##f"])]),
        (f"kvhc4{tag}-size", key, kv495, [("MozartHornConcerto4-lys/Score.ly", [r"^#\(set-global-staff-size 16\)"])]),
        (f"kvhc4{tag}-pb1", key, kv495, [("MozartHornConcerto4-lys/Score.ly", [("first", PB)])]),
        (f"kvhc4{tag}-pb2", key, kv495, [("MozartHornConcerto4-lys/Score.ly", [("second", PB)])]),
    ]
V.append(("kvhc4h-prlb", "kv", kv495, [("MozartHornConcerto4-lys/part.ily", [r"ragged-last-bottom = ##f"])]))


def apply(lines, dels, path):
    keep = [True] * len(lines)
    for d in dels:
        hits = 0
        if isinstance(d, tuple) and d[0] in ("first", "second"):
            idx = [i for i, l in enumerate(lines) if re.search(d[1], l)]
            i = idx[0 if d[0] == "first" else 1]
            keep[i] = False
            hits = 1
        elif isinstance(d, tuple):
            i = 0
            while i < len(lines):
                if re.search(d[0], lines[i]):
                    j = i
                    while not re.search(d[1], lines[j]):
                        j += 1
                    for k in range(i, j + 1):
                        keep[k] = False
                    hits += 1
                    i = j + 1
                else:
                    i += 1
        else:
            for i, l in enumerate(lines):
                if re.search(d, l):
                    keep[i] = False
                    hits += 1
        if hits == 0:
            raise SystemExit(f"no match for {d} in {path}")
    return [l for l, k in zip(lines, keep) if k]


for name, key, piece, edits in V:
    sha = C[key]
    patch = []
    for f, dels in edits:
        if not dels:
            continue
        path = f"ftp/{piece}/{f}"
        old = git("show", f"{sha}:{path}").splitlines(keepends=True)
        new = apply(old, dels, path)
        patch += difflib.unified_diff(old, new, f"a/{path}", f"b/{path}")
    # pD.ly: \posBeamA and \posHairpinA calls go when their definitions go
    if name == "op129-all":
        path = f"ftp/{piece}/beethoven_rondo_op129-lys/pD.ly"
        old = git("show", f"{sha}:{path}").splitlines(keepends=True)
        new = [l.replace("\\posBeamA ", "").replace("\\posHairpinA ", "") for l in old]
        patch += difflib.unified_diff(old, new, f"a/{path}", f"b/{path}")
    open(os.path.join(out, "variants", f"{name}.diff"), "w").writelines(patch)
    par = [s for s in states if s["piece"] == piece and s["sha"] == sha and s["kind"] != "variant"]
    if not par:
        # The state of the piece at this commit is that of its last earlier commit state
        order = list(C.values())
        cands = [s for s in states if s["piece"] == piece and s["kind"] == "commit" and order.index(s["sha"]) <= order.index(sha)]
        par = cands[-1:]
    states.append(dict(state=f"v-{name}", sha=sha, piece=piece, kind="variant", parent=par[0]["state"],
                       patch=f"variants/{name}.diff", head=False, pnc=False))
json.dump(states, open(os.path.join(out, "states.json"), "w"), indent=1)
print(len(states), "states", sum(1 for s in states if s["kind"] == "variant"), "variants")
