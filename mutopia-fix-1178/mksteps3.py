# Usage: mksteps3.py STEPS2.json FO-OPS.json STEPS3.json
# Derives the steps of round 9 from steps2.json: op149-21 c06 removes the
# staff padding override, the foot-separation commit of op149-23 comes back,
# the fingeringOrientations commits also remove the \set lines that apply to
# no fingered chord, the new spacing sets, op149-21 markup-system-spacing
# and s1-2 breakbefore in the spacing group, and op149-7 padding dropped.
import sys, json
S = "/tmp/claude-1000/-home-yiyu--t3-worktrees-MutopiaProject-t3-65772d5e-a4d6a1ef28d9eb8d/5bb88867-cb4c-44ea-aa86-60e38f3f0b65/scratchpad"
st = json.load(open(sys.argv[1])); fo = json.load(open(sys.argv[2]))
def find(pred):
    hits = [i for i, s in enumerate(st) if pred(json.dumps(s))]
    assert len(hits) == 1, hits
    return hits[0]
SGD = ["dl", r"^\s*\\override StaffGrouper #'staff-staff-spacing #'basic-distance"]
SGP = ["dl", r"^\s*\\override StaffGrouper #'staff-staff-spacing #'padding"]
LAYOUT = ["blkb", r"^\\layout \{", r"^\}"]
LAYOUT_KEEP = ["blk", r"^\\layout \{", r"^\}"]
i = find(lambda t: '"pick": "a8f560212"' in t)
st[i] = {"edits": [["ftp/DiabelliA/O149/op149-21/op149-21.ly", [["blk", r"^\\layout \{", r"^\}"]]]], "msg": f"{S}/msg/L-op149-21-sgp.txt"}
st.insert(i + 1, {"pick": "92c917095", "msg": f"{S}/msg/L-92c917095.txt"})
for piece, v in fo.items():
    if not v["changed"]: continue
    i = find(lambda t: f"/{piece}/{piece}.ly" in t and "fingeringOrientations" in t)
    st[i]["edits"][0][1] = v["ops"]
i = find(lambda t: "diabeli.op149.1/diabeli.op149.1.ly" in t and "system-system-spacing" in t)
st[i]["edits"] = [["ftp/DiabelliA/O149/diabeli.op149.1/diabeli.op149.1.ly", [["blk", r"^\s*system-system-spacing =", r"^\s*$"], LAYOUT_KEEP]]]
i = find(lambda t: "diabeli.op149.2/diabeli.op149.2.ly" in t and "system-system-spacing" in t)
st[i]["edits"] = [["ftp/DiabelliA/O149/diabeli.op149.2/diabeli.op149.2.ly", [LAYOUT]]]
i = find(lambda t: "op149-3/op149-3.ly" in t and "system-system-spacing" in t)
st[i]["edits"] = [["ftp/DiabelliA/O149/op149-3/op149-3.ly", [["blk", r"^\s*markup-system-spacing =", r"^\s*$"], ["blk", r"^\s*system-system-spacing =", r"^\s*$"], LAYOUT_KEEP]]]
i = find(lambda t: "op149-20/op149-20.ly" in t and "basic-distance" in t)
st[i] = {"edits": [["ftp/DiabelliA/O149/op149-20/op149-20.ly", [["blk", r"^\\paper \{", r"^\}"], ["dl", r"^\s*% add space between staves in piano staff\s*$"], SGP, SGD]]], "msg": f"{S}/msg/s-sp-op149-20.txt"}
i = find(lambda t: "s-sp-op149-21.txt" in t)
st[i] = {"edits": [["ftp/DiabelliA/O149/op149-21/op149-21.ly", [["blkb", r"^\\paper \{", r"^\}"]]]], "msg": f"{S}/msg/s-sp-op149-21-msp.txt"}
st = [s for s in st if "s-sp-op149-7.txt" not in s["msg"]]
i = find(lambda t: "s-sp-op149-25.txt" in t)
st.insert(i + 1, {"edits": [["ftp/DiabelliA/O163/diabeli.op163.s1-2/diabeli.op163.s1-2.ly", [["dl", r"^\s*breakbefore = ##t\s*$"]]]], "msg": f"{S}/msg/s-bb-s1-2.txt"})
json.dump(st, open(sys.argv[3], "w"), indent=1)
print(len(st), "steps")
