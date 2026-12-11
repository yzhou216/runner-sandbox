# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Summarize and plot the output of soak/run.sh.

    python3 -I soak/analyze.py <out> <title>

It writes <out>/summary.md with the scale table, the churn and long-run
results, and the per-client bandwidth, <out>/<scenario>/soak.csv with the
server's diagnostics, and PNG plots next to them.
"""

import csv
import datetime
import glob
import json
import math
import os
import re
import sys

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

# Reference palette, light mode: slots 1 to 3 and the text inks
BLUE, ORANGE, AQUA, YELLOW = "#257de0", "#f47230", "#00b894", "#f2a600"
INK, INK_2, GRID = "#191919", "#666666", "#e4e4e4"
TICK_HZ = 64.0
# Seconds after the clients start that the steady-state windows skip
WARMUP = float(os.environ.get("SOAK_WARMUP", "10"))
CHURN_WARMUP = float(os.environ.get("SOAK_CHURN_WARMUP", "60"))

plt.rcParams.update(
    {
        "font.size": 10,
        "text.color": INK,
        "axes.labelcolor": INK_2,
        "axes.edgecolor": GRID,
        "axes.grid": True,
        "grid.color": GRID,
        "grid.linewidth": 0.6,
        "xtick.color": INK_2,
        "ytick.color": INK_2,
        "axes.spines.top": False,
        "axes.spines.right": False,
        "lines.linewidth": 1.6,
        "legend.frameon": False,
        "figure.dpi": 120,
    }
)

SOAK = re.compile(r"^SOAK (.*)$")


def read_csv(path):
    if not os.path.exists(path):
        return []
    with open(path, newline="") as f:
        return list(csv.DictReader(f))


def num(value, default=math.nan):
    try:
        return float(value)
    except (TypeError, ValueError):
        return default


def read_soak(directory):
    """Parse the SOAK lines of a server and save them as soak.csv."""
    rows = []
    path = os.path.join(directory, "server.out")
    if not os.path.exists(path):
        return rows
    with open(path, errors="replace") as f:
        for line in f:
            match = SOAK.match(line.strip())
            if not match:
                continue
            row = {}
            for field in match.group(1).split(" "):
                key, _, value = field.partition("=")
                row[key] = value
            row["owned"] = row.get("owned", "[]").strip("[]").replace(",", " ")
            rows.append(row)
    if rows:
        with open(os.path.join(directory, "soak.csv"), "w", newline="") as f:
            writer = csv.DictWriter(f, fieldnames=list(rows[-1].keys()))
            writer.writeheader()
            writer.writerows(rows)
    return rows


def read_phases(directory):
    phases = {}
    path = os.path.join(directory, "phases.txt")
    if os.path.exists(path):
        with open(path) as f:
            for line in f:
                name, _, value = line.strip().partition(" ")
                phases[name] = float(value)
    return phases


def loadgen_totals(directory):
    """Sum the per-second totals of every loadgen process by second."""
    by_second = {}
    for path in sorted(glob.glob(os.path.join(directory, "lg-*.csv"))):
        for row in read_csv(path):
            second = round(num(row["wall"]))
            entry = by_second.setdefault(second, {})
            for key in (
                "connected",
                "bytes_recv",
                "bytes_sent",
                "packets_recv",
                "state_updates",
                "drops",
                "connects",
            ):
                entry[key] = entry.get(key, 0.0) + num(row[key], 0.0)
            entry["loop_max_ms"] = max(
                entry.get("loop_max_ms", 0.0), num(row["loop_max_ms"], 0.0)
            )
    return [dict(wall=k, **v) for k, v in sorted(by_second.items())]


def mean(values):
    values = [v for v in values if not math.isnan(v)]
    return sum(values) / len(values) if values else math.nan


def rate(rows, key, start, end):
    """Rate of a cumulative counter over the rows inside the window."""
    inside = [r for r in rows if start <= r["wall"] <= end]
    if len(inside) < 2:
        return math.nan
    first, last = inside[0], inside[-1]
    span = last["wall"] - first["wall"]
    return (last[key] - first[key]) / span if span > 0 else math.nan


def slope(points):
    """Least-squares slope of (x, y) points."""
    points = [(x, y) for x, y in points if not (math.isnan(x) or math.isnan(y))]
    if len(points) < 3:
        return math.nan
    mx = sum(x for x, _ in points) / len(points)
    my = sum(y for _, y in points) / len(points)
    sxx = sum((x - mx) ** 2 for x, _ in points)
    return sum((x - mx) * (y - my) for x, y in points) / sxx if sxx else math.nan


def fmt(value, digits=1):
    return "n/a" if value is None or math.isnan(value) else f"{value:.{digits}f}"


def scale_row(directory):
    name = os.path.basename(directory)
    phases = read_phases(directory)
    soak = read_soak(directory)
    sample = read_csv(os.path.join(directory, "sample.csv"))
    totals = loadgen_totals(directory)
    start = phases.get("load_start", 0.0) + WARMUP
    end = phases.get("load_end", math.inf) - 1.0
    if not math.isfinite(end):
        end = max([num(r["wall"]) for r in sample] or [start])
    window_samples = [r for r in sample if start <= num(r["wall"]) <= end]
    window_soak = [r for r in soak if start <= num(r["wall"]) <= end]
    fixed_rates = [
        num(r["fixed"]) * 1000.0 / num(r["interval_ms"]) for r in window_soak
    ]
    frame_rates = [
        num(r["frames"]) * 1000.0 / num(r["interval_ms"]) for r in window_soak
    ]
    conns = mean([num(r["conns"]) for r in window_samples])
    span = (
        num(window_samples[-1]["wall"]) - num(window_samples[0]["wall"])
        if len(window_samples) > 1
        else math.nan
    )
    sent = sum(num(r["sent_bytes"], 0.0) for r in window_samples[1:])
    connected = mean([r["connected"] for r in totals if start <= r["wall"] <= end])
    n = int(re.search(r"-n(\d+)$", name).group(1)) if re.search(r"-n(\d+)$", name) else 0
    row = {
        "scenario": name,
        "clients": n,
        "cpu_pct": mean([num(r["cpu_pct"]) for r in window_samples]),
        "rss_mb_max": max([num(r["rss_kb"]) for r in sample] or [math.nan]) / 1024,
        "rss_mb_end": (num(sample[-1]["rss_kb"]) / 1024) if sample else math.nan,
        "rss_mb_per_s": slope(
            [(num(r["wall"]), num(r["rss_kb"]) / 1024) for r in window_samples]
        ),
        "threads": max([num(r["threads"]) for r in sample] or [math.nan]),
        "ticks_per_s": mean(fixed_rates),
        "ticks_per_s_min": min(fixed_rates or [math.nan]),
        "frames_per_s": mean(frame_rates),
        "frame_ms_mean": 1000.0 / mean(frame_rates) if frame_rates else math.nan,
        "frame_ms_max": max([num(r["frame_max_ms"]) for r in window_soak] or [math.nan]),
        "entities_max": max([num(r["entities"]) for r in soak] or [math.nan]),
        "server_clients_mean": mean([num(r["clients"]) for r in window_soak]),
        "tcp_bytes_per_client_s": sent / span / conns if conns and span else math.nan,
        "payload_bytes_per_client_s": rate(totals, "bytes_recv", start, end) / connected
        if connected
        else math.nan,
        "packets_per_client_s": rate(totals, "packets_recv", start, end) / connected
        if connected
        else math.nan,
        "state_updates_per_client_s": rate(totals, "state_updates", start, end)
        / connected
        if connected
        else math.nan,
        "drops": max([r["drops"] for r in totals] or [0]),
        "loadgen_loop_max_ms": max([r["loop_max_ms"] for r in totals] or [math.nan]),
    }
    row["bytes_per_update_per_client"] = (
        row["rss_mb_per_s"] * 1048576 / row["frames_per_s"] / connected
        if connected and row["frames_per_s"]
        else math.nan
    )
    return row


def bandwidth_rows(directory):
    """Per-client rates from the client summaries, passive and active apart."""
    rows = []
    for path in sorted(glob.glob(os.path.join(directory, "cl-*.csv"))):
        rows.extend(read_csv(path))
    groups = {}
    for row in rows:
        seconds = num(row["connected_s"])
        if not seconds or seconds < 10:
            continue
        group = "passive" if row["passive"] == "true" else "active"
        groups.setdefault(group, []).append(
            {
                "bytes_per_s": num(row["bytes_recv"]) / seconds,
                "packets_per_s": num(row["packets_recv"]) / seconds,
                "state_updates_per_s": num(row["state_updates"]) / seconds,
                "piece_updates_per_s": num(row["piece_updates"]) / seconds,
                "sent_bytes_per_s": num(row["bytes_sent"]) / seconds,
                "lines_cleared": num(row.get("lines_cleared"), 0.0),
                "block_changes": num(row.get("block_changes"), 0.0),
            }
        )
    return {
        group: {key: mean([e[key] for e in entries]) for key in entries[0]}
        | {
            "clients": len(entries),
            "lines_cleared": sum(e["lines_cleared"] for e in entries),
            "block_changes": sum(e["block_changes"] for e in entries),
        }
        for group, entries in groups.items()
    }


def lines_result(directory):
    """Lines cleared and writes to existing blocks, from the server's counters
    and the clients' summaries."""
    soak = read_soak(directory)
    if not soak or "block_rewrites" not in soak[-1]:
        return None
    clients = []
    for path in sorted(glob.glob(os.path.join(directory, "cl-*.csv"))):
        clients.extend(read_csv(path))
    lines = sum(num(r.get("lines"), 0.0) for r in soak)
    moves = sum(num(r.get("block_moves"), 0.0) for r in soak)
    rewrites = sum(num(r.get("block_rewrites"), 0.0) for r in soak)
    seconds = sum(num(r["connected_s"], 0.0) for r in clients)
    received = sum(num(r["bytes_recv"], 0.0) for r in clients)
    return {
        "lines_cleared": int(lines),
        "block_moves": int(moves),
        "block_rewrites": int(rewrites),
        "moves_per_line": moves / lines if lines else math.nan,
        "rewrites_per_line": rewrites / lines if lines else math.nan,
        "client_seconds": seconds,
        "lines_per_client_minute": lines * 60.0 / seconds if seconds else math.nan,
        "payload_bytes_per_client_s": received / seconds if seconds else math.nan,
        "client_lines_cleared": int(sum(num(r["lines_cleared"], 0.0) for r in clients)),
        "client_block_changes": int(sum(num(r["block_changes"], 0.0) for r in clients)),
        "games_over": sum(1 for r in clients if r["end"] == "dropped"),
    }


def heap_excerpt(text, frames=8):
    """Keep heaptrack's size lines and, under each, the first source locations
    outside the standard library, since it cannot demangle the Rust symbols."""
    kept, depth = [], 0
    for line in text:
        stripped = line.strip()
        if "consumed" in stripped or stripped.isupper() or stripped.startswith(("total", "peak", "calls", "temporary", "bytes", "Debuggee")):
            kept.append(stripped)
            depth = 0
        elif stripped.startswith("at ") and "/rustc/" not in stripped and depth < frames:
            location = stripped[3:]
            if "/registry/src/" in location:
                location = location.split("/registry/src/", 1)[1].split("/", 1)[1]
            kept.append("    " + location)
            depth += 1
    return kept


def style_time_axis(ax):
    ax.set_xlabel("minutes since the server started")
    ax.margins(x=0.01)


def plot_churn(directory, title):
    soak = read_soak(directory)
    sample = read_csv(os.path.join(directory, "sample.csv"))
    phases = read_phases(directory)
    if not soak or not sample:
        return None
    t0 = phases.get("server_start", num(sample[0]["wall"]))
    st = [(num(r["wall"]) - t0) / 60 for r in soak]
    sm = [(num(r["wall"]) - t0) / 60 for r in sample]
    fig, axes = plt.subplots(3, 1, figsize=(9, 8.5), sharex=True)
    ax = axes[0]
    ax.plot(st, [num(r["clients"]) for r in soak], color=BLUE, label="clients on the server")
    ax.plot(st, [num(r["peers"]) for r in soak], color=ORANGE, label="lightyear PeerMetadata entries")
    ax.set_ylabel("count")
    ax.legend(loc="best", fontsize=9)
    ax.set_title("Connected clients", loc="left", fontsize=10, color=INK)
    ax = axes[1]
    ax.plot(st, [num(r["entities"]) for r in soak], color=BLUE, label="all entities")
    ax.plot(st, [num(r["owned_total"]) for r in soak], color=ORANGE, label="entities owned by clients")
    ax.plot(st, [num(r["orphans"]) for r in soak], color=AQUA, label="game entities with no owner")
    ax.set_ylabel("entities")
    ax.legend(loc="best", fontsize=9)
    ax.set_title("Server entity count", loc="left", fontsize=10, color=INK)
    ax = axes[2]
    ax.plot(sm, [num(r["rss_kb"]) / 1024 for r in sample], color=BLUE)
    ax.set_ylabel("MiB")
    ax.set_title("Server resident set size", loc="left", fontsize=10, color=INK)
    style_time_axis(ax)
    for ax in axes:
        ax.set_ylim(bottom=0)
        for key in ("load_start", "load_end"):
            if key in phases:
                ax.axvline((phases[key] - t0) / 60, color=INK_2, linewidth=0.8, linestyle=":")
    fig.suptitle(title, x=0.01, ha="left", fontsize=11, color=INK)
    fig.tight_layout()
    path = os.path.join(directory, "churn.png")
    fig.savefig(path)
    plt.close(fig)
    return path


def churn_result(directory):
    phases = read_phases(directory)
    soak = read_soak(directory)
    sample = read_csv(os.path.join(directory, "sample.csv"))
    if not soak or not sample:
        return None
    start, end = phases.get("load_start", 0) + CHURN_WARMUP, phases.get("load_end", math.inf)
    inside = [r for r in soak if start <= num(r["wall"]) <= end]
    inside_sample = [r for r in sample if start <= num(r["wall"]) <= end]
    half = (start + min(end, num(sample[-1]["wall"]))) / 2
    events = []
    for path in sorted(glob.glob(os.path.join(directory, "ev-*.csv"))):
        events.extend(read_csv(path))
    counts = {}
    for event in events:
        counts[event["event"]] = counts.get(event["event"], 0) + 1
    stale = [num(e["value"]) for e in events if e["event"] == "stale_dropped"]
    kills = 0
    if os.path.exists(os.path.join(directory, "kills.txt")):
        with open(os.path.join(directory, "kills.txt")) as f:
            kills = sum(1 for _ in f)
    last = soak[-1]
    loaded_last = inside[-1] if inside else last
    result = {
        "clients_mean": mean([num(r["clients"]) for r in inside]),
        "entities_mean_first_half": mean([num(r["entities"]) for r in inside if num(r["wall"]) < half]),
        "entities_mean_second_half": mean([num(r["entities"]) for r in inside if num(r["wall"]) >= half]),
        "entities_per_min": slope([(num(r["wall"]) / 60, num(r["entities"])) for r in inside]),
        "rss_mb_first_half": mean([num(r["rss_kb"]) / 1024 for r in inside_sample if num(r["wall"]) < half]),
        "rss_mb_second_half": mean([num(r["rss_kb"]) / 1024 for r in inside_sample if num(r["wall"]) >= half]),
        "rss_mb_per_min_second_half": slope(
            [(num(r["wall"]) / 60, num(r["rss_kb"]) / 1024) for r in inside_sample if num(r["wall"]) >= half]
        ),
        "rss_mb_max": max(num(r["rss_kb"]) for r in sample) / 1024,
        "orphans_max": max(num(r["orphans"]) for r in soak),
        "peers_at_load_end": num(loaded_last["peers"]),
        "clients_at_load_end": num(loaded_last["clients"]),
        "after_drain": {k: last.get(k) for k in ("clients", "sessions", "peers", "entities", "states", "tetrominoes", "blocks", "orphans", "owned_total", "archetypes", "entity_slots")},
        "rss_mb_after_drain": num(sample[-1]["rss_kb"]) / 1024,
        "ticks_per_s_min": min(num(r["fixed"]) * 1000 / num(r["interval_ms"]) for r in inside) if inside else math.nan,
        "frame_ms_max": max(num(r["frame_max_ms"]) for r in inside) if inside else math.nan,
        "events": counts,
        "processes_killed": kills,
        "stale_drop_s_mean": mean(stale),
        "stale_drop_s_max": max(stale or [math.nan]),
    }
    return result


def plot_scale_rss(out, title):
    """RSS of the debug server with ten clients, by frame rate."""
    series = [
        ("scale-debug-n10", "10 clients, frames back to back", BLUE),
        ("framecap1000us-debug-n10", "10 clients, at most 1000 frames/s", ORANGE),
        ("framecap15625us-debug-n10", "10 clients, at most 64 frames/s", AQUA),
        ("scale-debug-n1", "1 client, frames back to back", YELLOW),
    ]
    fig, ax = plt.subplots(figsize=(9, 4.5))
    drawn = 0
    for name, label, color in series:
        d = os.path.join(out, name)
        sample = read_csv(os.path.join(d, "sample.csv"))
        phases = read_phases(d)
        if not sample or "load_start" not in phases:
            continue
        t0 = phases["load_start"]
        ax.plot([num(r["wall"]) - t0 for r in sample], [num(r["rss_kb"]) / 1024 for r in sample], color=color, label=label)
        drawn += 1
    if not drawn:
        plt.close(fig)
        return None
    ax.set_xlabel("seconds since the clients started")
    ax.set_ylabel("MiB")
    ax.set_ylim(bottom=0)
    ax.set_title("Debug server resident set size", loc="left", fontsize=10, color=INK)
    ax.legend(loc="upper left", fontsize=9)
    fig.suptitle(title, x=0.01, ha="left", fontsize=11, color=INK)
    fig.tight_layout()
    path = os.path.join(out, "scale-rss.png")
    fig.savefig(path)
    plt.close(fig)
    return path


def plot_longrun(directories, title, out):
    fig, axes = plt.subplots(2, 1, figsize=(9, 6.5), sharex=True)
    colors = {"debug": BLUE, "release": ORANGE}
    for directory in directories:
        profile = os.path.basename(directory).split("-", 1)[1]
        soak = read_soak(directory)
        sample = read_csv(os.path.join(directory, "sample.csv"))
        phases = read_phases(directory)
        if not soak:
            continue
        t0 = phases.get("server_start", num(soak[0]["wall"]))
        color = colors.get(profile, AQUA)
        axes[0].plot([(num(r["wall"]) - t0) / 60 for r in soak], [num(r["tick"]) for r in soak], color=color, label=f"{profile} server")
        axes[1].plot([(num(r["wall"]) - t0) / 60 for r in sample], [num(r["rss_kb"]) / 1024 for r in sample], color=color, label=f"{profile} server")
        if "server_exit" in phases:
            for ax in axes:
                ax.axvline((phases["server_exit"] - t0) / 60, color=color, linewidth=0.8, linestyle=":")
    axes[0].set_ylabel("lightyear tick (u16)")
    axes[0].set_title("Server tick, which wraps at 65536 (1024 s at 64 Hz)", loc="left", fontsize=10, color=INK)
    axes[0].legend(loc="upper left")
    axes[1].set_ylabel("MiB")
    axes[1].set_ylim(bottom=0)
    axes[1].set_title("Server resident set size", loc="left", fontsize=10, color=INK)
    axes[1].legend(loc="lower right")
    style_time_axis(axes[1])
    fig.suptitle(title, x=0.01, ha="left", fontsize=11, color=INK)
    fig.tight_layout()
    path = os.path.join(out, "longrun.png")
    fig.savefig(path)
    plt.close(fig)
    return path


def longrun_result(directory):
    soak = read_soak(directory)
    phases = read_phases(directory)
    status = ""
    if os.path.exists(os.path.join(directory, "server.status")):
        with open(os.path.join(directory, "server.status")) as f:
            status = f.read().strip()
    panic = []
    out_path = os.path.join(directory, "server.out")
    if os.path.exists(out_path):
        with open(out_path, errors="replace") as f:
            panic = [line.strip() for line in f if line.startswith("SOAK_PANIC")]
    err_tail = []
    err_path = os.path.join(directory, "server.err")
    if os.path.exists(err_path):
        with open(err_path, errors="replace") as f:
            lines = f.readlines()
        hits = [i for i, line in enumerate(lines) if "panic" in line.lower()]
        start = max(0, (hits[0] if hits else len(lines)) - 12)
        err_tail = [line.rstrip("\n") for line in lines[start : start + 30]]
    wraps = [
        (num(a["t"]), num(b["t"]), a["tick"], b["tick"])
        for a, b in zip(soak, soak[1:])
        if num(b["tick"]) < num(a["tick"])
    ]
    def utc(key):
        if key not in phases:
            return "none"
        stamp = datetime.datetime.fromtimestamp(phases[key], datetime.timezone.utc)
        return f"{phases[key]:.3f} ({stamp.isoformat(timespec='milliseconds')})"

    excerpt = os.path.join(directory, "excerpt.txt")
    with open(excerpt, "w") as f:
        f.write(f"status: {status}\n")
        f.write(f"server_start: {utc('server_start')}\n")
        f.write(f"server_exit (seen by the 5 s poll): {utc('server_exit')}\n")
        if phases.get("server_exit") and phases.get("server_start"):
            f.write(f"exit_after_s: {phases['server_exit'] - phases['server_start']:.1f}\n")
        f.write("\nlast SOAK lines:\n")
        f.writelines(f"{'SOAK ' + ' '.join(f'{k}={v}' for k, v in r.items())}\n" for r in soak[-4:])
        f.write("\n".join(panic) + "\n")
        f.write("\nserver.err around the panic:\n")
        f.write("\n".join(err_tail) + "\n")
    sample = read_csv(os.path.join(directory, "sample.csv"))
    start = phases.get("load_start", 0.0) + 60.0
    end = phases.get("server_exit", phases.get("load_end", math.inf))
    window = [r for r in sample if start <= num(r["wall"]) <= end]
    window_soak = [r for r in soak if start <= num(r["wall"]) <= end]
    rss_mb_per_s = slope([(num(r["wall"]), num(r["rss_kb"]) / 1024) for r in window])
    frames_per_s = mean([num(r["frames"]) * 1000.0 / num(r["interval_ms"]) for r in window_soak])
    clients = mean([num(r["clients"]) for r in window_soak])
    events = []
    for path in sorted(glob.glob(os.path.join(directory, "ev-*.csv"))):
        events.extend(read_csv(path))
    # The server frees what a client used when its game ends, so also fit the
    # stretches between two games over
    cuts = sorted(num(e["wall"]) for e in events if e["event"] == "dropped" and start <= num(e["wall"]) <= end)
    segments = []
    for low, high in zip([start] + cuts, cuts + [end]):
        inside = [r for r in window if low + 5 <= num(r["wall"]) <= high - 1]
        inside_soak = [r for r in window_soak if low + 5 <= num(r["wall"]) <= high - 1]
        if len(inside) < 120:
            continue
        seg_slope = slope([(num(r["wall"]), num(r["rss_kb"]) / 1024) for r in inside])
        seg_frames = mean([num(r["frames"]) * 1000.0 / num(r["interval_ms"]) for r in inside_soak])
        seg_clients = mean([num(r["clients"]) for r in inside_soak])
        segments.append(
            {
                "start_s": low - phases.get("load_start", 0.0),
                "length_s": num(inside[-1]["wall"]) - num(inside[0]["wall"]),
                "rss_mb_per_hour": seg_slope * 3600,
                "rss_bytes_per_update_per_client": seg_slope * 1048576 / seg_frames / seg_clients
                if seg_frames and seg_clients
                else math.nan,
            }
        )
    per_update = sorted(g["rss_bytes_per_update_per_client"] for g in segments)
    return {
        "segments_between_games_over": segments,
        "median_segment_bytes_per_update_per_client": per_update[len(per_update) // 2] if per_update else math.nan,
        "status": status,
        "rss_window_s": (num(window[-1]["wall"]) - num(window[0]["wall"])) if len(window) > 1 else math.nan,
        "rss_mb_start": num(window[0]["rss_kb"]) / 1024 if window else math.nan,
        "rss_mb_max": max([num(r["rss_kb"]) for r in window] or [math.nan]) / 1024,
        "rss_mb_per_hour": rss_mb_per_s * 3600,
        "clients_mean": clients,
        "frames_per_s": frames_per_s,
        "rss_bytes_per_update_per_client": rss_mb_per_s * 1048576 / frames_per_s / clients
        if frames_per_s and clients
        else math.nan,
        "games_over": sum(1 for e in events if e["event"] == "dropped"),
        "uptime_s": num(soak[-1]["t"]) if soak else math.nan,
        "last_tick": soak[-1]["tick"] if soak else None,
        "wraps": wraps,
        "panic": panic,
        "rss_mb_end": num(read_csv(os.path.join(directory, "sample.csv"))[-1]["rss_kb"]) / 1024
        if read_csv(os.path.join(directory, "sample.csv"))
        else math.nan,
        "excerpt": excerpt,
    }


def main():
    out, title = sys.argv[1], sys.argv[2]
    lines = [f"# {title}", ""]
    results = {}

    patterns = ("scale-*", "bandwidth-*", "framecap*", "noheartbeat-*", "lines-*", "growth-*")
    scale_dirs = sorted(
        (
            d
            for pattern in patterns
            for d in glob.glob(os.path.join(out, pattern))
            if os.path.isdir(d)
        ),
        key=lambda d: (os.path.basename(d).split("-")[0], os.path.basename(d).split("-")[1], int(re.search(r"(\d+)$", d).group(1))),
    )
    if scale_dirs:
        rows = [scale_row(d) for d in scale_dirs]
        results["scale"] = rows
        lines += [
            "## Scale",
            "",
            f"Window: from {WARMUP:.0f} s after the clients start to their end.  CPU is in percent of one core.",
            "",
            "| scenario | clients | CPU % | RSS max MiB | RSS growth MiB/s | RSS growth B per update per client | ticks/s mean (min) | frames/s | frame mean ms | frame max ms | server→client TCP B/s per client | payload B/s per client | packets/s per client | SharedGameState updates/s per client | drops |",
            "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|",
        ]
        for r in rows:
            lines.append(
                f"| {r['scenario']} | {r['clients']} | {fmt(r['cpu_pct'])} | {fmt(r['rss_mb_max'])} | {fmt(r['rss_mb_per_s'], 2)} | {fmt(r['bytes_per_update_per_client'], 1)} | "
                f"{fmt(r['ticks_per_s'])} ({fmt(r['ticks_per_s_min'])}) | {fmt(r['frames_per_s'], 0)} | "
                f"{fmt(r['frame_ms_mean'], 3)} | {fmt(r['frame_ms_max'], 1)} | {fmt(r['tcp_bytes_per_client_s'], 0)} | "
                f"{fmt(r['payload_bytes_per_client_s'], 0)} | {fmt(r['packets_per_client_s'])} | "
                f"{fmt(r['state_updates_per_client_s'])} | {int(r['drops'])} |"
            )
        lines.append("")
        bandwidth = [d for d in scale_dirs if os.path.basename(d).startswith("bandwidth")]
        for d in bandwidth:
            groups = bandwidth_rows(d)
            results[os.path.basename(d)] = groups
            lines += [f"## Bandwidth per client ({os.path.basename(d)})", "", "| clients | n | payload B/s received | packets/s | SharedGameState updates/s | Tetromino updates/s | payload B/s sent | lines cleared | updates of existing blocks |", "|---|---|---|---|---|---|---|---|---|"]
            for group, g in sorted(groups.items()):
                lines.append(
                    f"| {group} | {g['clients']} | {fmt(g['bytes_per_s'], 0)} | {fmt(g['packets_per_s'])} | "
                    f"{fmt(g['state_updates_per_s'])} | {fmt(g['piece_updates_per_s'])} | {fmt(g['sent_bytes_per_s'], 0)} | "
                    f"{int(g['lines_cleared'])} | {int(g['block_changes'])} |"
                )
            lines.append("")

    for d in sorted(glob.glob(os.path.join(out, "lines-*"))):
        result = lines_result(d)
        if result is None:
            continue
        results[f"{os.path.basename(d)}-lines"] = result
        lines += [f"## Line clears ({os.path.basename(d)})", "",
                  "Clients place each piece with a line-clearing heuristic and keep one cell of the bottom row empty, "
                  "so every cleared line has blocks below it.  The server counts the lines cleared and the writes to "
                  "existing blocks: moves change the cell, rewrites leave it as it was.  Lightyear sends both, and "
                  "the client ignores a rewrite, so `client block changes` counts moves only.", "",
                  "| lines cleared | block moves | block rewrites | moves per line | rewrites per line | lines per client-minute | payload B/s per client | client block changes | games over |",
                  "|---|---|---|---|---|---|---|---|---|",
                  f"| {result['lines_cleared']} | {result['block_moves']} | {result['block_rewrites']} | "
                  f"{fmt(result['moves_per_line'], 2)} | {fmt(result['rewrites_per_line'], 2)} | "
                  f"{fmt(result['lines_per_client_minute'], 2)} | {fmt(result['payload_bytes_per_client_s'], 0)} | "
                  f"{result['client_block_changes']} | {result['games_over']} |", ""]

    for d in sorted(glob.glob(os.path.join(out, "noheartbeat-*"))):
        events = []
        for path in sorted(glob.glob(os.path.join(d, "ev-*.csv"))):
            events.extend(read_csv(path))
        table = {}
        for e in events:
            entry = table.setdefault((e["label"], e["event"]), [])
            entry.append(num(e["value"]))
        results[os.path.basename(d)] = {f"{k[0]} {k[1]}": len(v) for k, v in table.items()}
        lines += [f"## Clients that never send a heartbeat ({os.path.basename(d)})", "",
                  "`mute` clients connect and never send a heartbeat; `steady` clients send one every second.  "
                  "`stale_dropped` is a drop by the server, with the seconds since the client connected, "
                  "and `stale_not_dropped` means the server kept it for 12 s.", "",
                  "| clients | event | count | mean s | max s |", "|---|---|---|---|---|"]
        for (label, event), values in sorted(table.items()):
            lines.append(f"| {label} | {event} | {len(values)} | {fmt(mean(values), 2)} | {fmt(max(values), 2)} |")
        lines.append("")

    for d in sorted(glob.glob(os.path.join(out, "heaptrack-*"))):
        path = os.path.join(d, "heaptrack.txt")
        if os.path.exists(path):
            with open(path, errors="replace") as f:
                text = f.read().splitlines()
            lines += [f"## Heap profile ({os.path.basename(d)})", "",
                      "Size lines of `heaptrack.txt` with the first source locations under each.", "",
                      "```"] + heap_excerpt(text)[:80] + ["```", ""]

    rss_plot = plot_scale_rss(out, title)
    if rss_plot:
        lines += ["## Server memory by frame rate", "", f"Plot: `{os.path.relpath(rss_plot, out)}`", ""]

    for d in sorted(glob.glob(os.path.join(out, "churn-*"))):
        result = churn_result(d)
        if result is None:
            continue
        plot = plot_churn(d, f"{title}: churn with about 20 clients")
        results[os.path.basename(d)] = result
        lines += [f"## Churn ({os.path.basename(d)})", "", f"Plot: `{os.path.relpath(plot, out)}`", "", "```json", json.dumps(result, indent=2, default=str), "```", ""]

    longrun_dirs = sorted(glob.glob(os.path.join(out, "longrun-*")))
    if longrun_dirs:
        plot = plot_longrun(longrun_dirs, f"{title}: long run", out)
        lines += ["## Long run", "", f"Plot: `{os.path.relpath(plot, out)}`", ""]
        for d in longrun_dirs:
            result = longrun_result(d)
            results[os.path.basename(d)] = result
            lines += [f"### {os.path.basename(d)}", "", "```json", json.dumps(result, indent=2, default=str), "```", ""]
            with open(result["excerpt"]) as f:
                lines += ["```", f.read().rstrip(), "```", ""]

    with open(os.path.join(out, "summary.md"), "w") as f:
        f.write("\n".join(lines) + "\n")
    with open(os.path.join(out, "summary.json"), "w") as f:
        json.dump(results, f, indent=2, default=str)
    print("\n".join(lines))


if __name__ == "__main__":
    main()
