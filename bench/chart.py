# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Draw the comparison chart of the client builds.

    chart.py OUT.png TIMING.jsonl BUILDS.jsonl RESULTS_A RESULTS_B

TIMING.jsonl holds the builds.jsonl and sizes.jsonl lines of the run that
built every profile on one runner, and BUILDS.jsonl those of the run whose
builds were measured, for the sizes the first lacks.  RESULTS_A and
RESULTS_B are two directories of report.py output (summary.json), measured
on two runners.
"""

import json
import pathlib
import sys

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

out = sys.argv[1]
read = lambda path: [json.loads(line) for line in
                     pathlib.Path(path).read_text().splitlines() if line.strip()]
lines, measured_builds = read(sys.argv[2]), read(sys.argv[3])
runs = [json.loads((pathlib.Path(d) / "summary.json").read_text()) for d in sys.argv[4:6]]
sizes = {b["variant"]: b for b in measured_builds + lines if "raw" in b}
clients = {b["variant"]: b for b in lines if b.get("item") == "client"}
opts = {b["variant"]: b for b in lines if b.get("item") == "wasm-opt"}

# The builds measured in a browser
BUILDS = ["dev", "release", "release-Oz", "wr-z", "wr-z-Oz", "wr-z-O3",
          "wr-s-O3", "wr-thin-Oz"]
builds = [b for b in BUILDS if b in sizes or any(b in r for r in runs)]


# wasm-opt levels that the one-runner build skipped, from the measured run
fallback = {b["variant"]: b for b in measured_builds if b.get("item") == "wasm-opt"}


def build_times(name):
    opt = opts.get(name) or fallback.get(name)
    base = opt["base"] if opt else name
    client = clients.get(base)
    if not client:
        return None, None
    extra = opt["seconds"] if opt else 0
    edit = (client["edit_s"] + client.get("edit2_s", client["edit_s"])) / 2
    return client["cold_s"] + client["bindgen_s"] + extra, edit + client["bindgen_s"] + extra


def measured(run, section, key):
    return lambda name: run.get(name, {}).get(section, {}).get(key)


INK, MUTED, GRID = "#191919", "#666666", "#e6e6e6"
SERIES = ["#257de0", "#f47230"]
panels = [
    ("client_bg.wasm size (MB)",
     [("raw", lambda n: sizes[n]["raw"] / 1e6 if n in sizes else None),
      ("brotli -q 11", lambda n: sizes[n]["brotli"] / 1e6 if n in sizes else None)],
     "{:.1f}"),
    ("Build time on one runner, AMD EPYC 9V45 (s)",
     [("from scratch", lambda n: build_times(n)[0]),
      ("one-line edit to deployed", lambda n: build_times(n)[1])],
     "{:.0f}"),
    ("Firefox: first rendered board (ms after navigation)",
     [("runner A (AMD EPYC 9V74)", measured(runs[0], "firefox_load", "board")),
      ("runner B (Intel Xeon 6975P-C)", measured(runs[1], "firefox_load", "board"))],
     "{:.0f}"),
    ("Firefox: WebAssembly work per frame, mean (ms)",
     [("runner A (AMD EPYC 9V74)", measured(runs[0], "firefox_session", "work_mean")),
      ("runner B (Intel Xeon 6975P-C)", measured(runs[1], "firefox_session", "work_mean"))],
     "{:.2f}"),
]

fig, axes = plt.subplots(2, 2, figsize=(14, 10), dpi=150)
height = 0.38
for ax, (title, series, label) in zip(axes.flat, panels):
    top = 0
    for k, (name, get) in enumerate(series):
        values = [get(b) for b in builds]
        ys = [i + (k - 0.5) * height for i in range(len(builds))]
        ax.barh(ys, [v or 0 for v in values], height=height * 0.92,
                color=SERIES[k], label=name)
        for y, v in zip(ys, values):
            ax.text(v or 0, y, " " + ("not measured" if v is None else label.format(v)),
                    va="center", ha="left", color=INK if v is not None else MUTED,
                    fontsize=8)
        top = max([top, *(v for v in values if v is not None)])
    ax.set_yticks(range(len(builds)), builds, color=INK)
    ax.invert_yaxis()
    ax.set_xlim(0, top * 1.28)
    ax.set_title(title, loc="left", color=INK, fontsize=11, pad=24)
    ax.tick_params(axis="x", colors=MUTED, labelsize=8)
    ax.tick_params(axis="y", length=0)
    for side in ("top", "right", "left"):
        ax.spines[side].set_visible(False)
    ax.spines["bottom"].set_color("#bbbbbb")
    ax.grid(axis="x", color=GRID)
    ax.set_axisbelow(True)
    ax.legend(loc="lower left", bbox_to_anchor=(0, 1.0), ncol=2, frameon=False,
              fontsize=8, labelcolor=INK, borderaxespad=0.2, handlelength=1.2)

fig.suptitle(
    "milestone-2 WebAssembly client: build profiles on GitHub ubuntu-24.04 runners\n"
    "dev = cargo build (as deploy-client.sh); wr-* = [profile.wasm-release] with fat LTO "
    "(wr-thin: thin), codegen-units = 1, opt-level z (wr-s: s); -Oz/-O3 = wasm-opt",
    x=0.01, ha="left", color=INK, fontsize=11)
fig.tight_layout()
fig.savefig(out)
