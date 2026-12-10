# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Summarize the measurements of one measure.sh session.

    summarize.py OUT

Reads the PROBE lines in OUT/firefox.log and the CPU marks in
OUT/timeline.txt between the session's start and end, prints a Markdown
table, and writes the numbers to OUT/summary.json.
"""

import json
import re
import statistics
import sys

out = sys.argv[1]

marks = {}
cpu = {}
with open(f"{out}/timeline.txt") as timeline:
    for line in timeline:
        epoch, _, text = line.rstrip("\n").split(" ", 2)
        if text in ("session start", "session end"):
            marks[text.split()[1]] = float(epoch)
        elif text.startswith("cpu "):
            _, which, total, *names = text.split()
            cpu[which] = (float(total), dict(n.split("=") for n in names))

start, end = marks["start"], marks["end"]
probes = []
with open(f"{out}/firefox.log", errors="replace") as log:
    for line in log:
        found = re.search(r"PROBE (t=.*)", line)
        epoch = float(line.split(" ", 1)[0])
        if found and start <= epoch <= end:
            probes.append({k: float(v) for k, v in
                           (pair.split("=") for pair in found.group(1).split())})

seconds = sum(p["seconds"] for p in probes)
frames = sum(p["frames"] for p in probes)


def per_frame(key):
    return sum(p[key] * p["frames"] for p in probes) / frames


wall = end - start
cpu_seconds = cpu["end"][0] - cpu["start"][0]
names = sorted(set(cpu["start"][1]) | set(cpu["end"][1]))
by_name = {
    n: float(cpu["end"][1].get(n, 0)) - float(cpu["start"][1].get(n, 0))
    for n in names
}
summary = {
    "session_s": round(wall, 1),
    "probe_lines": len(probes),
    "fps_mean": round(frames / seconds, 2),
    "fps_min": round(min(p["frames"] / p["seconds"] for p in probes), 2),
    "main_ms_per_frame": round(per_frame("main_ms"), 3),
    "busy_ms_per_frame": round(per_frame("busy_ms"), 3),
    "busy_ms_per_frame_median": round(
        statistics.median(p["busy_ms"] for p in probes), 3),
    "redraw_board_us_per_frame": round(per_frame("board_us"), 2),
    "redraw_side_us_per_frame": round(per_frame("side_us"), 2),
    "tiles_painted": int(sum(p["painted"] for p in probes)),
    "materials_added": int(sum(p["added"] for p in probes)),
    "materials_added_per_s": round(sum(p["added"] for p in probes) / seconds, 2),
    "materials_removed_per_s": round(
        sum(p["removed"] for p in probes) / seconds, 2),
    "materials_at_end": int(probes[-1]["materials"]),
    "materials_max": int(max(p["materials"] for p in probes)),
    "firefox_cpu_s": round(cpu_seconds, 2),
    "firefox_cpu_per_wall_s": round(cpu_seconds / wall, 3),
    "firefox_cpu_s_by_process": {n: round(s, 2) for n, s in by_name.items() if s},
}

with open(f"{out}/summary.json", "w") as dump:
    json.dump(summary, dump, indent=2)

print("| metric | value |")
print("| --- | --- |")
for name, value in summary.items():
    print(f"| {name} | {value} |")
