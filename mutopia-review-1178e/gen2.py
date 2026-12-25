import json, subprocess, sys
repo, scope, out = sys.argv[1:4]
d = json.load(open(scope))
jobs = []
for c, v in d.items():
    if len(v["sets"]) < 2:
        continue
    parent = subprocess.check_output(["git", "-C", repo, "rev-parse", c + "^"], text=True).strip()
    f = v["file"]
    piece = f[len("ftp/"):].rsplit("/", 1)[0]
    st = [f"f{c}-{r['line']} {parent} {f} {r['line']}d" for r in v["sets"]]
    for i in range(0, len(st), 8):
        jobs.append({"job": f"r2-{c}-{i // 8}", "piece": piece, "states": "\n".join(st[i:i + 8])})
json.dump(jobs, open(out, "w"), indent=0)
print(len(jobs), sum(len(j["states"].split("\n")) for j in jobs))
