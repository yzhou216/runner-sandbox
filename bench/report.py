# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Summarize the results of bench.py and build.sh as Markdown tables.

    report.py RESULTS [CHART.png]

RESULTS holds results.jsonl and builds.jsonl.  With CHART, also draws the
main numbers per build with matplotlib.
"""

import json
import pathlib
import statistics
import sys

results_dir = pathlib.Path(sys.argv[1])
lines = lambda name: [json.loads(line) for line in
                      ((results_dir / name).read_text().splitlines()
                       if (results_dir / name).exists() else []) if line.strip()]
results = lines("results.jsonl")
builds = lines("builds.jsonl")

sizes = {b["variant"]: b for b in builds if "raw" in b}
clients = {b["variant"]: b for b in builds if b.get("item") == "client"}
opts = {b["variant"]: b for b in builds if b.get("item") == "wasm-opt"}
servers = {b["profile"]: b for b in builds if b.get("item") == "server"}

ORDER = ["dev", "release", "release-Oz", "release-Os", "release-O3",
         "wr-z", "wr-z-Oz", "wr-z-Os", "wr-z-O3",
         "wr-s", "wr-s-Oz", "wr-s-Os", "wr-s-O3",
         "wr-thin", "wr-thin-Oz", "wr-thin-O3"]
order = lambda names: sorted(names, key=lambda n: (ORDER.index(n) if n in ORDER else 99, n))
mb = lambda n: f"{n / 1e6:.2f}"
med = lambda xs: statistics.median(xs) if xs else None
mean = lambda xs: statistics.fmean(xs) if xs else None


def fmt(value, digits=0):
    return "-" if value is None else f"{value:.{digits}f}"


def table(header, rows):
    out = ["| " + " | ".join(header) + " |",
           "|" + "|".join("---" for _ in header) + "|"]
    out += ["| " + " | ".join(str(c) for c in row) + " |" for row in rows]
    return "\n".join(out)


def build_time(variant):
    base = opts[variant]["base"] if variant in opts else variant
    client = clients.get(base)
    if not client:
        return None, None, None
    extra = opts[variant]["seconds"] if variant in opts else 0
    edit = mean([client["edit_s"], client.get("edit2_s", client["edit_s"])])
    return client["cold_s"], edit + client["bindgen_s"] + extra, extra


summary = {}
rows = []
for variant in order(sizes):
    s = sizes[variant]
    cold, edit, opt = build_time(variant)
    base = opts[variant]["base"] if variant in opts else variant
    rows.append([variant, clients.get(base, {}).get("profile", "-"),
                 mb(s["raw"]), mb(s["gzip"]), mb(s["brotli"]),
                 fmt(cold), fmt(edit), fmt(opt) if variant in opts else "-",
                 mb(s["sections"].get("code", 0)),
                 mb(sum(v for k, v in s["sections"].items() if k.startswith("custom")))])
    summary.setdefault(variant, {}).update(
        raw=s["raw"], gzip=s["gzip"], brotli=s["brotli"], cold_s=cold, edit_s=edit)
print("## Sizes and build times\n")
print(table(["build", "profile", "raw MB", "gzip MB", "brotli MB", "cold build s",
             "edit to deploy s", "wasm-opt s", "code MB", "custom sections MB"], rows))
print("\nServers:", ", ".join(f"{p} {b['seconds']} s ({b['target']} target)"
                              for p, b in servers.items()))


def browser_tables(kind):
    loads = [r for r in results if r["type"] == "load" and r["kind"] == kind]
    sessions = [r for r in results if r["type"] == "session" and r["kind"] == kind]
    names = order({r["variant"] for r in loads + sessions})
    rows = []
    for variant in names:
        mine = [r for r in loads if r["variant"] == variant]
        mark = lambda name: med([r["marks"][name] for r in mine if name in r["marks"]])
        shown = lambda name: med([r["shown"][name] for r in mine if name in r["shown"]])
        values = {"module": mark("module"), "start": mark("start"),
                  "frame1": mark("frame1"), "frame2": mark("frame2"),
                  "board": shown("board"), "piece": shown("piece"),
                  "piece_mark": mark("first-piece")}
        summary.setdefault(variant, {})[f"{kind}_load"] = values
        rows.append([variant, len(mine), sum(r["reached"] for r in mine),
                     *(fmt(values[k]) for k in
                       ("module", "start", "frame1", "frame2", "board",
                        "piece_mark", "piece")),
                     sum(len(r["errors"]) for r in mine)])
    print(f"\n## {kind}: loading (median ms since navigation start)\n")
    print(table(["build", "loads", "reached", "module", "wasm start", "frame 1",
                 "frame 2", "board shown", "piece mark", "piece shown",
                 "errors"], rows))
    rows = []
    for variant in names:
        mine = [r for r in sessions if r["variant"] == variant and r.get("dt")]
        if not mine:
            continue
        get = lambda f: mean([f(r) for r in mine])
        content = lambda r: max(r["cpu"].values()) if r["cpu"] else 0
        values = {
            "fps": get(lambda r: r["fps"]),
            "dt_p50": get(lambda r: r["dt"]["p50"]),
            "dt_p95": get(lambda r: r["dt"]["p95"]),
            "dt_p99": get(lambda r: r["dt"]["p99"]),
            "work_mean": get(lambda r: r["work"].get("mean")),
            "work_p95": get(lambda r: r["work"].get("p95")),
            "main_mean": get(lambda r: r["main"].get("mean")),
            "cpu_total": get(lambda r: r["cpu_total"]),
            "cpu_top": get(content),
            "server_cpu": get(lambda r: r["server_cpu"]),
            "rss_mb": get(lambda r: r["rss_max_kb"] / 1024),
        }
        summary.setdefault(variant, {})[f"{kind}_session"] = values
        rows.append([variant, len(mine),
                     *(fmt(values[k], d) for k, d in
                       (("fps", 1), ("dt_p50", 1), ("dt_p95", 1), ("dt_p99", 1),
                        ("work_mean", 2), ("work_p95", 2), ("main_mean", 2),
                        ("cpu_total", 0), ("cpu_top", 0), ("server_cpu", 0),
                        ("rss_mb", 0))),
                     " / ".join(fmt(r["work"].get("mean"), 2) for r in mine)])
    print(f"\n## {kind}: {mine[0]['seconds'] if mine else ''} s sessions (mean of runs)\n")
    print(table(["build", "runs", "fps", "dt p50 ms", "dt p95 ms", "dt p99 ms",
                 "work mean ms", "work p95 ms", "main mean ms", "browser CPU %",
                 "busiest process CPU %", "server CPU %", "largest RSS MB",
                 "work mean per run"], rows))
    busiest = {}
    for r in sessions:
        for comm, pct in r["cpu"].items():
            busiest.setdefault((r["variant"], comm), []).append(pct)
    print("\nCPU by process (mean %):")
    for variant in names:
        parts = [f"{comm} {mean(v):.0f}" for (var, comm), v in busiest.items()
                 if var == variant and mean(v) >= 1]
        print(f"- {variant}: " + ", ".join(parts))


for kind in ("firefox", "chrome"):
    if any(r.get("kind") == kind for r in results):
        browser_tables(kind)

server_rows = [r for r in results if r["type"] == "server"]
if server_rows:
    print("\n## Servers\n")
    print(table(["mode", "build", "clients", "connections", "CPU %", "RSS max MB",
                 "peak RSS MB", "updates/s", "update mean us", "ticks/s",
                 "tick mean us", "tick p99 us (worst 5 s)", "tick max us"],
                [[r["mode"], r["build"], r["clients"], r["connections"],
                  fmt(r["cpu"], 0), fmt(r["rss_kb_max"] / 1024, 0),
                  fmt(r["hwm_kb"] / 1024, 0), fmt(r["updates_per_s"], 0),
                  fmt(r["update_mean_us"], 1), fmt(r["ticks_per_s"], 1),
                  fmt(r["tick_mean_us"], 1), fmt(r["tick_p99_us_max"], 0),
                  fmt(r["tick_max_us"], 0)] for r in server_rows]))

memory = [r for r in results if r["type"] == "memory"]
if memory:
    def at(samples, t):
        return min(samples, key=lambda s: abs(s[0] - t))[1] / 1024 if samples else None

    def growth(r):
        late = [s for s in r["samples"] if s[0] >= 60]
        ups = [u for u in r["updates"] if u[0] >= 60]
        if len(late) < 2 or len(ups) < 2:
            return None, None
        kb = late[-1][1] - late[0][1]
        per_s = kb / (late[-1][0] - late[0][0])
        per_update = kb * 1024 / max(1, ups[-1][1] - ups[0][1])
        return per_s, per_update

    print("\n## Server memory over time\n")
    print(table(["mode", "build", "clients", "RSS 10 s MB", "60 s", "120 s", "180 s",
                 "peak MB", "updates/s", "growth after 60 s KB/s",
                 "growth bytes per update"],
                [[r["mode"], r["build"], r["clients"],
                  *(fmt(at(r["samples"], t), 0) for t in (10, 60, 120, 180)),
                  fmt(r["hwm_kb"] / 1024, 0),
                  fmt(r["updates"][-1][1] / r["updates"][-1][0] if r["updates"] else None, 0),
                  fmt(growth(r)[0], 0), fmt(growth(r)[1], 1)] for r in memory]))

errors = [r for r in results if r["type"] == "error"]
if errors:
    print("\n## Errors\n")
    for r in errors:
        print("-", json.dumps(r))

(results_dir / "summary.json").write_text(json.dumps(summary, indent=1))

if len(sys.argv) > 2:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    measured = [v for v in order(summary) if "firefox_session" in summary[v]]
    panels = [
        ("client_bg.wasm, brotli -q 11 (MB)", lambda s: s["brotli"] / 1e6, "{:.1f}"),
        ("Cold build (s)", lambda s: s["cold_s"], "{:.0f}"),
        ("Edit to deployed client (s)", lambda s: s["edit_s"], "{:.0f}"),
        ("Firefox: first rendered board (ms)", lambda s: s["firefox_load"]["board"], "{:.0f}"),
        ("Firefox: frame work, mean (ms)", lambda s: s["firefox_session"]["work_mean"], "{:.2f}"),
        ("Firefox: CPU over 60 s (% of a core)", lambda s: s["firefox_session"]["cpu_total"], "{:.0f}"),
    ]
    ink, muted, bar = "#191919", "#666666", "#257de0"
    fig, axes = plt.subplots(2, 3, figsize=(15, 7.5), dpi=150)
    for ax, (title, get, label) in zip(axes.flat, panels):
        values = []
        for v in measured:
            try:
                values.append(get(summary[v]))
            except (KeyError, TypeError):
                values.append(None)
        y = range(len(measured))
        ax.barh(y, [v or 0 for v in values], color=bar, height=0.6)
        for i, v in zip(y, values):
            ax.text((v or 0), i, " " + ("-" if v is None else label.format(v)),
                    va="center", ha="left", color=ink, fontsize=9)
        ax.set_yticks(list(y), measured, color=ink)
        ax.invert_yaxis()
        ax.set_title(title, loc="left", color=ink, fontsize=11)
        ax.tick_params(axis="x", colors=muted, labelsize=8)
        ax.tick_params(axis="y", length=0)
        for side in ("top", "right", "left"):
            ax.spines[side].set_visible(False)
        ax.spines["bottom"].set_color("#cccccc")
        ax.grid(axis="x", color="#eeeeee")
        ax.set_axisbelow(True)
        top = max((v for v in values if v is not None), default=1)
        ax.set_xlim(0, top * 1.25)
    fig.suptitle("milestone-2 client builds, measured on one GitHub ubuntu-24.04 runner",
                 x=0.01, ha="left", color=ink, fontsize=13)
    fig.tight_layout()
    fig.savefig(sys.argv[2])
