# For each fingeringOrientations commit, list each removed \set with its
# variable and governed line range in the parent, and the lines in that
# range that hold a chord with a fingering.
import re, subprocess, sys, json
repo = sys.argv[1]
def git(*a): return subprocess.check_output(["git", "-C", repo, *a], text=True)
out = {}
for c in git("rev-list", "--reverse", "f060ae2df..1ab4e4663", "--grep=remove fingeringOrientations").split():
    f = [l for l in git("show", "--name-only", "--format=", c).split() if l.endswith(".ly")][0]
    src = git("show", f"{c}^:{f}").split("\n")
    removed = []
    for l in git("show", "--format=", "-U0", c).split("\n"):
        m = re.match(r"@@ -(\d+)", l)
        if m:
            removed.append(int(m.group(1)))
    # Variables: lines matching ^name = {
    starts = [(i + 1, m.group(1)) for i, l in enumerate(src) if (m := re.match(r"^([A-Za-z]+)\s*=", l))]
    def var_of(n):
        v = None
        for s, name in starts:
            if s <= n: v = (s, name)
        return v
    rows = []
    for n in removed:
        vs, vname = var_of(n)
        nxt = [s for s, _ in starts if s > vs]
        vend = nxt[0] - 1 if nxt else len(src)
        sets = [i + 1 for i in range(vs - 1, vend) if "fingeringOrientations" in src[i]]
        later = [s for s in sets if s > n]
        end = later[0] - 1 if later else vend
        chords = [i + 1 for i in range(n, end) if re.search(r"<[^>]*-\s*\d[^>]*>", src[i])]
        rows.append(dict(line=n, var=vname, text=src[n - 1].strip(), range=[n, end], chordlines=chords))
    out[c[:9]] = dict(file=f, sets=rows)
json.dump(out, open(sys.argv[2], "w"), indent=1)
for c, d in out.items():
    print(c, d["file"].split("/")[-1])
    for r in d["sets"]:
        print("  ", r["line"], r["var"], r["text"], r["range"], r["chordlines"][:30])
