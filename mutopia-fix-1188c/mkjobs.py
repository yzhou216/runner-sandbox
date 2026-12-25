# Usage: mkjobs.py SPEC.json JOBS.json
# SPEC: list of [name, commit, target, patches, color] where target is
# DS (David score), DP (David parts), D (both), or H.
import json, sys

D = "CharpentierMA/H490/DavidEtJonathas"
H = "RameauJP/HippolyteEtAricie"
lys = f"{D}/DavidEtJonathas-lys"
parts = ["dessus1", "dessus2", "haute-contre", "taille", "basse", "voix", "basse-continue"]
spec = json.load(open(sys.argv[1]))
jobs = []
for name, commit, target, patches, color in spec:
    j = {"name": name, "commit": commit, "patches": patches, "color": color}
    if target == "H":
        j["pieces"] = [H]
    else:
        j["pieces"] = [D]
        if target == "DS":
            j["drop"] = [f"{lys}/DavidEtJonathas-{p}.ly" for p in parts]
        elif target == "DP":
            j["drop"] = [f"{lys}/DavidEtJonathas.ly"]
    jobs.append(j)
json.dump(jobs, open(sys.argv[2], "w"), indent=1)
print(len(jobs), "jobs")
