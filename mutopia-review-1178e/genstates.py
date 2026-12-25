# Writes states.json: one matrix entry per job, each with a list of states
# "label sha piece file sedexpr" (file and sedexpr "-" for none).
import json, subprocess, itertools, sys
repo, pieces_txt, out = sys.argv[1], sys.argv[2], sys.argv[3]
def git(*a): return subprocess.check_output(["git", "-C", repo, *a], text=True).strip()
BASE = "f060ae2dfdd6234f8e7baf5267b461eb405904e3"
rows = [l.rstrip("\n").split("\t") for l in open(pieces_txt) if l.strip()]
states = {}  # piece -> list of (label, sha, file, sed)
for short, ps in rows:
    sha = git("rev-parse", short)
    for p in ps.split():
        states.setdefault(p, [("base", BASE, "-", "-")])
        states[p].append((short, sha, "-", "-"))
D = "ftp/DiabelliA/O149/"
def var(piece, label, at, f, sets):
    states[piece].append((label, git("rev-parse", at), f, ";".join(f"{a}d" if a == b else f"{a},{b}d" for a, b in sets)))
# Single-setting variants
P10 = D + "op149-10/op149-10.ly"
var("DiabelliA/O149/op149-10", "v10-msp", "a3ea55bda^", P10, [(27, 27)])
var("DiabelliA/O149/op149-14", "v14-msp", "7a1e99be5^", D + "op149-14/op149-14.ly", [(27, 27)])
var("DiabelliA/O149/op149-21", "v21-pad", "a586a15b1^", D + "op149-21/op149-21.ly", [(33, 33)])
var("DiabelliA/O149/op149-21", "v21-ott", "b84ffd30a^", D + "op149-21/op149-21.ly", [(47, 47)])
var("DiabelliA/O149/op149-17", "v17-msp", "484393d80^", D + "op149-17/op149-17.ly", [(27, 27)])
var("DiabelliA/O149/op149-7", "v7-msp", "7371373aa^", D + "op149-7/op149-7.ly", [(27, 27)])
f25 = D + "op149-25/op149-25.ly"
for n, l in (("msp", 28), ("pad", 34), ("ott", 52)):
    var("DiabelliA/O149/op149-25", f"v25-{n}", "d5305c1c2^", f25, [(l, l)])
# Subsets
def subsets(piece, tag, at, f, settings, sizes):
    for k in sizes:
        for combo in itertools.combinations(settings, k):
            var(piece, f"v{tag}-" + "+".join(n for n, _ in combo), at, f, sorted(r for _, r in combo))
s1 = [("msp", (26, 31)), ("sss", (33, 37)), ("top", (39, 39)), ("pad", (45, 45)), ("bd", (46, 46)), ("ott", (62, 62))]
subsets("DiabelliA/O149/diabeli.op149.1", "1", "41f631f4d^", D + "diabeli.op149.1/diabeli.op149.1.ly", s1, (1, 2, 3))
s2 = [("msp", (27, 32)), ("sss", (34, 38)), ("top", (40, 40)), ("pad", (47, 47)), ("bd", (48, 48)), ("ott", (72, 72))]
subsets("DiabelliA/O149/diabeli.op149.2", "2", "0d988f022^", D + "diabeli.op149.2/diabeli.op149.2.ly", s2, (1, 2))
s3 = [("msp", (27, 31)), ("sss", (33, 37)), ("top", (39, 39)), ("pad", (45, 45)), ("bd", (46, 46)), ("ott", (66, 66))]
subsets("DiabelliA/O149/op149-3", "3", "2c929c39d^", D + "op149-3/op149-3.ly", s3, (1, 2, 3, 4, 5, 6))
s4 = [("msp", (28, 32)), ("sss", (34, 38)), ("top", (40, 40)), ("bd", (47, 47)), ("ott", (63, 63))]
subsets("DiabelliA/O149/op149-4", "4", "a49b523da^", D + "op149-4/op149-4.ly", s4, (1, 2))
B = "ftp/BeethovenLv/O129/beethoven_rondo_op129/beethoven_rondo_op129-lys/beethoven_rondo_op129.ly"
P = "BeethovenLv/O129/beethoven_rondo_op129"
var(P, "v129-sss", "b71f5f2ce^", B, [(50, 50)])
var(P, "v129-mind", "b71f5f2ce^", B, [(114, 117)])
var(P, "v129-mind+top", "b71f5f2ce^", B, [(51, 51), (114, 117)])
var("JoplinS/maple", "vmaple-top", "1ab4e4663^", "ftp/JoplinS/maple/maple.ly", [(24, 24)])
# Jobs: split long lists into chunks of 16
jobs = []
for p, st in sorted(states.items()):
    for i in range(0, len(st), 16):
        chunk = st[i:i + 16]
        jobs.append({"job": f"{p.replace('/', '_')}-{i // 16}", "piece": p,
                     "states": "\n".join(" ".join(s) for s in chunk)})
json.dump(jobs, open(out, "w"), indent=0)
print(len(jobs), "jobs", sum(len(s) for s in states.values()), "states")
