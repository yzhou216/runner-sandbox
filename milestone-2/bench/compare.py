#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Print Markdown tables that compare the server benchmark of the snapshots.

Usage: compare.py <directory>

The directory holds the JSON files that the bench jobs upload: one
`<snapshot>-<profile>.json` from each job, and a
`<snapshot>-<profile>-profile.json` where the per-system profile ran.  Each
timing is the median of the repetitions' means, followed by the range of those
means in parentheses.  Timings are in microseconds per tick.
"""

import json
import sys
from pathlib import Path

PROFILES = ["release", "dev"]
INPUTS = ["Left", "Right", "Rotate", "Down", "Hold", "HardDrop"]
SYSTEMS = ["gravity", "deactivate_if_stuck", "delete_full_lines", "spawn_next_tetromino"]


def load(directory):
    results = [json.loads(path.read_text()) for path in sorted(Path(directory).rglob("*.json"))]
    bench = [result for result in results if result.get("kind") == "bench"]
    profile = [result for result in results if result.get("kind") == "profile"]
    return order(bench), order(profile)


def order(results):
    """Sort by profile, then snapshot, with the baseline first."""

    def key(result):
        meta = result["meta"]
        profile = PROFILES.index(meta["profile"]) if meta["profile"] in PROFILES else len(PROFILES)
        return (profile, meta["snapshot"] != "baseline", meta["snapshot"])

    return sorted(results, key=key)


def number(value, digits=1):
    return "n/a" if value is None else f"{value:,.{digits}f}"


def timed(stats):
    stats = stats or {}
    spread = f"{number(stats.get('mean_min'))} to {number(stats.get('mean_max'))}"
    return f"{number(stats.get('mean'))} ({spread})"


def table(header, rows):
    lines = ["| " + " | ".join(header) + " |", "|" + " --- |" * len(header)]
    lines += ["| " + " | ".join(str(cell) for cell in row) + " |" for row in rows]
    return "\n".join(lines)


def rows_by_clients(results, level):
    """Yield (meta, entry) for each client count of each result."""
    for result in results:
        for entry in result.get(level, []):
            yield result["meta"], entry


def runners(bench, profile):
    rows = [
        [meta["snapshot"], meta["profile"], kind, meta["cpu"], meta["threads"],
         f"{meta['reps']} x {meta['ticks']} (+{meta['warmup']})"]
        for kind, results in (("bench", bench), ("profile", profile))
        for meta in (result["meta"] for result in results)
    ]
    return table(["snapshot", "profile", "test", "CPU", "threads", "reps x ticks (+warmup)"], rows)


def micro(bench):
    rows = []
    for meta, entry in rows_by_clients(bench, "micro"):
        summary = entry["summary"]
        rows.append([
            meta["profile"], entry["clients"], meta["snapshot"], timed(summary["total"]),
            number(summary["total"]["p50"]), number(summary["total"]["p95"]),
            number(summary["fixed"]["mean"]), number(summary["inputs"]["mean"]),
            number(summary["update"]["mean"]), number(summary["input_events_per_tick"], 2),
            number(summary["obstacles_per_client"], 0), number(summary["lines_per_client_per_s"], 2),
            number(summary["games_alive"], 0),
        ])
    return table(
        ["profile", "N", "snapshot", "tick mean (range)", "p50", "p95", "fixed step",
         "input events", "app update", "events/tick", "obstacles/client", "lines/client/s",
         "games alive"],
        rows,
    )


def inputs(bench):
    rows = [
        [meta["profile"], entry["clients"], meta["snapshot"]]
        + [number(entry.get("input_us", {}).get(kind), 2) for kind in INPUTS]
        for meta, entry in rows_by_clients(bench, "micro")
    ]
    return table(["profile", "N", "snapshot"] + INPUTS, rows)


def e2e(bench):
    rows = []
    for meta, entry in rows_by_clients(bench, "e2e"):
        summary = entry["summary"]
        bytes_per_s = summary["bytes_per_client_s"]
        rows.append([
            meta["profile"], entry["clients"], meta["snapshot"], timed(summary["server"]),
            number(summary["server"]["p50"]), number(summary["server"]["p95"]),
            number(summary["fixed"]["mean"]),
            number(None if bytes_per_s is None else bytes_per_s / 1024, 2),
            number(summary["packets_per_client_s"]), number(summary["state_updates_per_client_s"]),
            number(summary["piece_updates_per_client_s"]), number(summary["block_updates_per_client_s"]),
            number(summary["obstacles_per_client"], 0), number(summary["lines_per_client_per_s"], 2),
            number(summary["games_alive"], 0),
        ])
    return table(
        ["profile", "N", "snapshot", "server update mean (range)", "p50", "p95", "fixed step",
         "KiB/client/s", "packets/client/s", "state updates/client/s", "piece updates/client/s",
         "block updates/client/s", "obstacles/client", "lines/client/s", "games alive"],
        rows,
    )


def systems(profile):
    rows = []
    for meta, entry in rows_by_clients(profile, "profile"):
        summary = entry["summary"]
        rows.append(
            [meta["profile"], entry["clients"], meta["snapshot"]]
            + [number(summary["systems"].get(name)) for name in SYSTEMS]
            + [number(summary["fixed"])]
        )
    return table(["profile", "N", "snapshot"] + SYSTEMS + ["fixed step"], rows)


def changes(bench):
    """Mean of each snapshot against the baseline's for the same profile, level and N."""
    means = {}
    for level, part in (("micro", "total"), ("e2e", "server")):
        for meta, entry in rows_by_clients(bench, level):
            key = (meta["profile"], level, entry["clients"])
            means.setdefault(key, {})[meta["snapshot"]] = entry["summary"][part]
    rows = []
    for (profile, level, clients), by_snapshot in means.items():
        base = by_snapshot.get("baseline")
        for snapshot, stats in by_snapshot.items():
            if snapshot == "baseline" or base is None:
                continue
            bounds = [stats["mean_min"], stats["mean_max"], base["mean_min"], base["mean_max"]]
            change = (100 * (stats["mean"] / base["mean"] - 1)
                      if base["mean"] and stats["mean"] is not None else None)
            overlap = (None if None in bounds
                       else stats["mean_min"] <= base["mean_max"] and base["mean_min"] <= stats["mean_max"])
            rows.append([
                profile, level, clients, timed(base), snapshot, timed(stats),
                "n/a" if change is None else f"{change:+.1f}%",
                {None: "n/a", True: "yes", False: "no"}[overlap],
            ])
    return table(
        ["profile", "level", "N", "baseline", "snapshot", "snapshot mean", "change", "ranges overlap"],
        rows,
    ) if rows else "Only one snapshot ran, so there is nothing to compare."


def main():
    bench, profile = load(sys.argv[1])
    sections = [
        ("Runners", runners(bench, profile)),
        ("Change against the baseline", changes(bench)),
        ("Game-logic microbenchmark, µs per tick", micro(bench)),
        ("Microbenchmark, µs per input event by kind", inputs(bench)),
        ("End-to-end with N crossbeam clients, server µs per tick and traffic per client",
         e2e(bench)),
        ("Per-system profile of the fixed step, µs per tick", systems(profile)),
    ]
    print("# milestone-2 server benchmark\n")
    print("Timings are the median of the repetitions' means, with the range of the means in"
          " parentheses.  A tick lasts 15,625 µs (64 Hz).\n")
    for title, body in sections:
        print(f"## {title}\n\n{body}\n")


if __name__ == "__main__":
    main()
