# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Summarize the measurements of measure.sh sessions.

    summarize.py BASELINE CANDIDATE

Reads the PROBE lines in each directory's firefox.log and the CPU marks in
its timeline.txt between the session's start and end, writes the numbers to
summary.json there, and prints a Markdown table of both sessions with the
candidate's change from the baseline.  "Isolated Web Co" is the content
process that runs the client; "firefox" is the parent process, which also
composites the page and runs WebGL in software on a runner.
"""

import json
import statistics
import sys


def summarize(out):
    marks = {}
    cpu = {}
    with open(f"{out}/timeline.txt") as timeline:
        for line in timeline:
            epoch, _, text = line.rstrip("\n").split(" ", 2)
            if text in ("session start", "session end"):
                marks[text.split()[1]] = float(epoch)
            elif text.startswith("cpu "):
                _, which, total, *names = text.split()
                cpu[which] = (float(total),
                              {n: float(s) for n, s in (p.split("=") for p in names)})

    start, end = marks["start"], marks["end"]
    probes = []
    with open(f"{out}/firefox.log", errors="replace") as log:
        for line in log:
            epoch, _, text = line.partition(" ")
            _, found, fields = text.partition("PROBE ")
            if found and start <= float(epoch) <= end:
                pairs = fields.strip().strip('"').split()
                probes.append({k: float(v) for k, v in (p.split("=") for p in pairs)})

    seconds = sum(p["seconds"] for p in probes)
    frames = sum(p["frames"] for p in probes)

    def per_frame(key):
        return sum(p[key] * p["frames"] for p in probes) / frames

    def total(key):
        return sum(p[key] for p in probes)

    def cpu_of(name):
        return cpu["end"][1].get(name, 0) - cpu["start"][1].get(name, 0)

    wall = end - start
    firefox_cpu = cpu["end"][0] - cpu["start"][0]
    summary = {
        "session_s": round(wall, 1),
        "frames": int(frames),
        "fps_mean": round(frames / seconds, 2),
        "main_ms_per_frame": round(per_frame("main_ms"), 3),
        "busy_ms_per_frame": round(per_frame("busy_ms"), 3),
        "busy_ms_median_of_seconds": round(
            statistics.median(p["busy_ms"] for p in probes), 3),
        "redraw_board_us_per_frame": round(per_frame("board_us"), 2),
        "redraw_side_us_per_frame": round(per_frame("side_us"), 2),
        "tiles_painted": int(total("painted")),
        "materials_added": int(total("added")),
        "materials_added_per_s": round(total("added") / seconds, 2),
        "materials_removed_per_s": round(total("removed") / seconds, 2),
        "materials_max": int(max(p["materials"] for p in probes)),
        "materials_at_end": int(probes[-1]["materials"]),
        "firefox_cpu_s": round(firefox_cpu, 2),
        "firefox_cpu_s_per_s": round(firefox_cpu / wall, 3),
        "content_cpu_ms_per_frame": round(cpu_of("Isolated_Web_Co") * 1e3 / frames, 3),
        "parent_cpu_ms_per_frame": round(cpu_of("firefox") * 1e3 / frames, 2),
    }
    with open(f"{out}/summary.json", "w") as dump:
        json.dump(summary, dump, indent=2)
    return summary


baseline, candidate = (summarize(out) for out in sys.argv[1:3])
print("| metric | baseline | candidate | change |")
print("| --- | ---: | ---: | ---: |")
for name, before in baseline.items():
    after = candidate[name]
    change = f"{(after - before) / before * 100:+.1f}%" if before else ""
    print(f"| {name} | {before} | {after} | {change} |")
