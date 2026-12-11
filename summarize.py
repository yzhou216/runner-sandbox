# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Summarize the measure.sh sessions of one job.

    summarize.py OUT

Reads each session directory OUT/<n>-<snapshot>: the PROBE lines in its
firefox.log and the CPU marks in its timeline.txt between the session's start
and end.  Writes the numbers to summary.json in each session directory and
prints two Markdown tables: every session, and the mean of each snapshot with
the lowest and highest session and the change of the candidate's mean from
the baseline's.  "Isolated Web Co" is the content process that runs the
client; "firefox" is the parent process, which also composites the page and
runs WebGL in software on a runner.
"""

import glob
import json
import os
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
    summary = {
        "session_s": round(wall, 1),
        "fps": round(frames / seconds, 2),
        "busy_ms/frame": round(per_frame("busy_ms"), 3),
        "main_ms/frame": round(per_frame("main_ms"), 3),
        "redraw_board_us/frame": round(per_frame("board_us"), 2),
        "redraw_side_us/frame": round(per_frame("side_us"), 2),
        "tiles_painted/s": round(total("painted") / seconds, 2),
        "materials_added/s": round(total("added") / seconds, 2),
        "materials_removed/s": round(total("removed") / seconds, 2),
        "materials_max": int(max(p["materials"] for p in probes)),
        "content_cpu_ms/frame": round(cpu_of("Isolated_Web_Co") * 1e3 / frames, 3),
        "parent_cpu_ms/frame": round(cpu_of("firefox") * 1e3 / frames, 2),
        "firefox_cpu_s/s": round((cpu["end"][0] - cpu["start"][0]) / wall, 3),
    }
    with open(f"{out}/summary.json", "w") as dump:
        json.dump(summary, dump, indent=2)
    return summary


sessions = sorted(os.path.dirname(path)
                  for path in glob.glob(f"{sys.argv[1]}/*-*/timeline.txt"))
results = [(os.path.basename(s), os.path.basename(s).split("-", 1)[1], summarize(s))
           for s in sessions]
metrics = list(results[0][2])

print("| session | " + " | ".join(metrics) + " |")
print("| --- |" + " ---: |" * len(metrics))
for name, _, summary in results:
    print(f"| {name} | " + " | ".join(str(summary[m]) for m in metrics) + " |")
print()

by_snapshot = {
    snapshot: [summary for _, s, summary in results if s == snapshot]
    for snapshot in ("baseline", "candidate")
}
print("| metric | baseline mean (min to max) | candidate mean (min to max) | change |")
print("| --- | ---: | ---: | ---: |")
for metric in metrics:
    cells = []
    means = []
    for snapshot in ("baseline", "candidate"):
        values = [summary[metric] for summary in by_snapshot[snapshot]]
        mean = statistics.mean(values) if values else 0
        means.append(mean)
        cells.append(f"{mean:.3g} ({min(values):.3g} to {max(values):.3g})"
                     if values else "-")
    change = f"{(means[1] - means[0]) / means[0] * 100:+.1f}%" if means[0] else ""
    print(f"| {metric} | {cells[0]} | {cells[1]} | {change} |")
