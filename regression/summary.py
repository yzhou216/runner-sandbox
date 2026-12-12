#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Results of the milestone-2 regression workflow.

    summary.py record ROW SNAPSHOT STATUS [RESULT]
        Print one job's result as JSON.  STATUS is the job's status so far,
        and RESULT the result.json of a feature script, if it wrote one.
        Its known failures and its input counts go along.

    summary.py checks SNAPSHOT
        Print the results of the checks job as JSON, from the step outcomes
        in FMT, CLIPPY_SERVER, CLIPPY_CLIENT, NEXTEST and NEXTEST_SUMMARY.

    summary.py table DIRECTORY SNAPSHOTS
        Print a Markdown table of every result under DIRECTORY, one row per
        check or feature and one column per snapshot in the JSON list
        SNAPSHOTS, followed by the failed checks, the known failures, and
        the keys whose input message the server received more than once.
"""

import json
import os
import sys
from pathlib import Path

ROWS = [
    "build", "fmt", "clippy-server", "clippy-client", "nextest",
    "basic", "lines-score", "level-up", "hard-drop", "hold", "game-over",
    "multi-client-kill", "multi-client-stop",
]


def record(row, snapshot, status, result=None):
    entry = {"row": row, "snapshot": snapshot, "status": status,
             "detail": "", "failures": []}
    if result and Path(result).exists():
        data = json.loads(Path(result).read_text())
        known = data.get("known", [])
        entry["detail"] = (f"{data['passed']}/{data['total']} checks"
                           + (f", {len(known)} known" if known else ""))
        entry["failures"] = data.get("failures", [])
        entry["known"] = known
        entry["stopped"] = data.get("stopped")
        entry["inputs"] = data.get("inputs")
        if data["failed"] and status == "success":
            entry["status"] = "failure"
    return entry


def checks(snapshot):
    env = os.environ
    entries = [
        record("fmt", snapshot, env.get("FMT", "")),
        record("clippy-server", snapshot, env.get("CLIPPY_SERVER", "")),
        record("clippy-client", snapshot, env.get("CLIPPY_CLIENT", "")),
        record("nextest", snapshot, env.get("NEXTEST", "")),
    ]
    entries[-1]["detail"] = env.get("NEXTEST_SUMMARY", "")
    return entries


def table(directory, snapshots):
    results = {}
    for path in sorted(Path(directory).rglob("*.json")):
        data = json.loads(path.read_text())
        for entry in data if isinstance(data, list) else [data]:
            results[(entry["row"], entry["snapshot"])] = entry
    words = {"success": "pass", "failure": "**fail**",
             "cancelled": "cancelled", "skipped": "skipped"}
    lines = ["# milestone-2 regression", "",
             "| | " + " | ".join(snapshots) + " |",
             "|---|" + "---|" * len(snapshots)]
    for row in ROWS:
        cells = []
        for snapshot in snapshots:
            entry = results.get((row, snapshot))
            if entry is None:
                cells.append("no result")
                continue
            word = words.get(entry["status"], entry["status"] or "no result")
            cells.append(word + (f" ({entry['detail']})"
                                 if entry["detail"] else ""))
        lines.append(f"| {row} | " + " | ".join(cells) + " |")
    failures = [
        f"- {row} ({snapshot}): `{f['check']}`: {f['detail']}"
        for row in ROWS for snapshot in snapshots
        for f in results.get((row, snapshot), {}).get("failures", [])
    ]
    if failures:
        lines += ["", "## Failed checks", ""] + failures
    known = [
        f"- {row} ({snapshot}): `{k['check']}`: known: {k['issue']} of "
        + ", ".join(f"`{key}`" for key in k["keys"])
        + (f"; the script stopped at step `{entry['stopped']}`"
           if entry.get("stopped") else "")
        for row in ROWS for snapshot in snapshots
        for entry in [results.get((row, snapshot)) or {}]
        for k in entry.get("known") or []
    ]
    if known:
        lines += ["", "## Known failures", "",
                  "A key of the step, or of the step before it, reached the "
                  "server twice and was applied twice; the job passes.", ""] + known
    twice = [
        f"- {row} ({snapshot}): {inputs['keys']} keys, {inputs['received']} "
        f"input messages; more than one at "
        + ", ".join(f"`{k}`" for k in inputs["more_than_once"])
        for row in ROWS for snapshot in snapshots
        for inputs in [(results.get((row, snapshot)) or {}).get("inputs")]
        if inputs and inputs["more_than_once"]
    ]
    if twice:
        lines += ["", "## Keys received more than once (diagnostic)", "",
                  "Seconds since the start, client, key, and messages.", ""]
        lines += twice
    return "\n".join(lines)


def main(args):
    if args[0] == "record":
        print(json.dumps(record(*args[1:])))
    elif args[0] == "checks":
        print(json.dumps(checks(args[1])))
    elif args[0] == "table":
        print(table(args[1], json.loads(args[2])))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
