#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Print Markdown tables that compare the server benchmark of the snapshots.

Usage: compare.py <directory>

The directory holds the JSON files that the bench jobs upload: one
`<snapshot>-<profile>.json` from each job, a
`<snapshot>-<profile>-profile.json` where the per-system profile ran, and
`<snapshot>-<profile>-reference.json` and
`<snapshot>-<profile>-reference-profile.json` where the job of a snapshot other
than the baseline also measured the baseline on the same runner.  Each timing is the
median of the repetitions' means, followed by the range of those means in
parentheses.  Timings are in microseconds per tick.
"""

import json
import sys
from pathlib import Path

PROFILES = ["release", "dev"]
INPUTS = ["Left", "Right", "Rotate", "Down", "Hold", "HardDrop"]
SYSTEMS = ["gravity", "deactivate_if_stuck", "delete_full_lines", "spawn_next_tetromino"]
# Timings that the change tables compare, by level
PARTS = [("micro", "total"), ("e2e", "server"), ("e2e", "replication")]


def load(directory):
    """Return the bench results and the profiles, each as a pair of the jobs'
    own results and the same-runner references."""
    results = [json.loads(path.read_text()) for path in sorted(Path(directory).rglob("*.json"))]

    def split(kind):
        matching = [result for result in results if result.get("kind") == kind]
        return (order([result for result in matching if not result["meta"].get("reference_for")]),
                order([result for result in matching if result["meta"].get("reference_for")]))

    return split("bench"), split("profile")


def order(results):
    """Sort by profile, then snapshot, with the baseline first."""

    def key(result):
        meta = result["meta"]
        profile = PROFILES.index(meta["profile"]) if meta["profile"] in PROFILES else len(PROFILES)
        return (profile, meta["snapshot"] != "baseline", meta["snapshot"],
                meta.get("reference_for") or "")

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


def label(meta):
    reference_for = meta.get("reference_for")
    return f"{meta['snapshot']} (beside {reference_for})" if reference_for else meta["snapshot"]


def runners(bench, profile):
    rows = [
        [label(meta), meta["profile"], kind, meta["cpu"], meta["threads"],
         f"{meta['reps']} x {meta['ticks']} (+{meta['warmup']})",
         meta.get("replication_ms", "n/a") if kind == "bench" else "n/a"]
        for kind, results in (("bench", bench), ("profile", profile))
        for meta in (result["meta"] for result in results)
    ]
    return table(
        ["snapshot", "profile", "test", "CPU", "threads", "reps x ticks (+warmup)",
         "e2e replication interval (ms)"],
        rows,
    )


def micro(bench):
    rows = []
    for meta, entry in rows_by_clients(bench, "micro"):
        summary = entry["summary"]
        rows.append([
            meta["profile"], entry["clients"], label(meta), timed(summary["total"]),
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
        [meta["profile"], entry["clients"], label(meta)]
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
            meta["profile"], entry["clients"], label(meta), timed(summary["server"]),
            number(summary["server"]["p50"]), number(summary["server"]["p95"]),
            number(summary["fixed"]["mean"]),
            number((summary.get("replication") or {}).get("mean")),
            number(None if bytes_per_s is None else bytes_per_s / 1024, 2),
            number(summary["packets_per_client_s"]), number(summary["state_updates_per_client_s"]),
            number(summary["piece_updates_per_client_s"]), number(summary["block_updates_per_client_s"]),
            number(summary["obstacles_per_client"], 0), number(summary["lines_per_client_per_s"], 2),
            number(summary["games_alive"], 0),
        ])
    return table(
        ["profile", "N", "snapshot", "server update mean (range)", "p50", "p95", "fixed step",
         "replication", "KiB/client/s", "packets/client/s", "state updates/client/s", "piece updates/client/s",
         "block updates/client/s", "obstacles/client", "lines/client/s", "games alive"],
        rows,
    )


def systems(profile):
    rows = []
    for meta, entry in rows_by_clients(profile, "profile"):
        summary = entry["summary"]
        rows.append(
            [meta["profile"], entry["clients"], label(meta)]
            + [number(summary["systems"].get(name)) for name in SYSTEMS]
            + [number(summary["fixed"])]
        )
    return table(["profile", "N", "snapshot"] + SYSTEMS + ["fixed step"], rows)


def summaries(result, level):
    return {entry["clients"]: entry["summary"] for entry in result.get(level, [])}


def change_rows(base, other):
    """Compare each timing of one result against the baseline result."""
    rows = []
    for level, part in PARTS:
        base_summaries = summaries(base, level)
        for clients, summary in summaries(other, level).items():
            stats = summary.get(part)
            ref = base_summaries.get(clients, {}).get(part)
            if stats is None or ref is None:
                continue
            bounds = [stats["mean_min"], stats["mean_max"], ref["mean_min"], ref["mean_max"]]
            change = (100 * (stats["mean"] / ref["mean"] - 1)
                      if ref["mean"] and stats["mean"] is not None else None)
            overlap = (None if None in bounds
                       else stats["mean_min"] <= ref["mean_max"] and ref["mean_min"] <= stats["mean_max"])
            rows.append([
                other["meta"]["profile"], f"{level} {part}", clients, timed(ref),
                other["meta"]["snapshot"], timed(stats),
                "n/a" if change is None else f"{change:+.1f}%",
                {None: "n/a", True: "yes", False: "no"}[overlap],
                "yes" if base["meta"]["cpu"] == other["meta"]["cpu"] else "no",
            ])
    return rows


def changes(pairs, missing):
    rows = [row for base, other in pairs for row in change_rows(base, other)]
    return table(
        ["profile", "timing", "N", "baseline", "snapshot", "snapshot mean", "change",
         "ranges overlap", "same CPU"],
        rows,
    ) if rows else missing


def system_time(summary, name):
    return summary.get("fixed") if name == "fixed step" else summary.get("systems", {}).get(name)


def system_changes(pairs):
    """Each system's time against the baseline's, as baseline -> snapshot (change)."""
    rows = []
    for base, other in pairs:
        base_summaries = summaries(base, "profile")
        for clients, summary in summaries(other, "profile").items():
            ref = base_summaries.get(clients)
            if ref is None:
                continue
            cells = []
            for name in SYSTEMS + ["fixed step"]:
                before, after = system_time(ref, name), system_time(summary, name)
                change = (f" ({100 * (after / before - 1):+.1f}%)"
                          if before and after is not None else "")
                cells.append(f"{number(before)} -> {number(after)}{change}")
            rows.append([other["meta"]["profile"], clients, other["meta"]["snapshot"]] + cells)
    return table(["profile", "N", "snapshot"] + SYSTEMS + ["fixed step"], rows) if rows else (
        "No job profiled the baseline beside another snapshot.")


def same_runner(bench, references):
    """Pair each snapshot with the baseline that its own job measured."""
    by_key = {(result["meta"]["snapshot"], result["meta"]["profile"]): result for result in bench}
    return [
        (reference, by_key[key])
        for reference in references
        for key in [(reference["meta"]["reference_for"], reference["meta"]["profile"])]
        if key in by_key
    ]


def across_jobs(bench):
    """Pair each snapshot with the baseline job of the same profile."""
    baselines = {result["meta"]["profile"]: result
                 for result in bench if result["meta"]["snapshot"] == "baseline"}
    return [
        (baselines[result["meta"]["profile"]], result)
        for result in bench
        if result["meta"]["snapshot"] != "baseline" and result["meta"]["profile"] in baselines
    ]


def main():
    (bench, references), (profile, profile_references) = load(sys.argv[1])
    every_bench = order(bench + references)
    every_profile = order(profile + profile_references)
    sections = [
        ("Runners", runners(every_bench, every_profile)),
        ("Change against the baseline on the same runner",
         changes(same_runner(bench, references), "No job measured the baseline beside another snapshot.")),
        ("Per-system profile against the baseline on the same runner, µs per tick",
         system_changes(same_runner(profile, profile_references))),
        ("Change against the baseline job, possibly on another CPU",
         changes(across_jobs(bench), "Only one snapshot ran, so there is nothing to compare.")),
        ("Game-logic microbenchmark, µs per tick", micro(every_bench)),
        ("Microbenchmark, µs per input event by kind", inputs(every_bench)),
        ("End-to-end with N crossbeam clients, server µs per tick and traffic per client",
         e2e(every_bench)),
        ("Per-system profile of the fixed step, µs per tick", systems(every_profile)),
    ]
    print("# milestone-2 server benchmark\n")
    print("Timings are the median of the repetitions' means, with the range of the means in"
          " parentheses.  A tick lasts 15,625 µs (64 Hz).\n")
    for title, body in sections:
        print(f"## {title}\n\n{body}\n")


if __name__ == "__main__":
    main()
