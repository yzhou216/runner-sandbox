# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Sample a server process and its TCP connections until it exits.

    python3 -I soak/sample.py --pid PID --port PORT --out sample.csv

Each row has the process's CPU time, its CPU use over the interval in percent
of one core, its resident set size, its thread count, its open descriptors,
and, from `ss -tin`, the number of established connections on the port and
the bytes the server got acknowledged and received on them in the interval.
"""

import argparse
import os
import re
import subprocess
import time

CLK_TCK = os.sysconf("SC_CLK_TCK")
BYTES = re.compile(r"\b(bytes_acked|bytes_received):(\d+)")


def proc_stat(pid):
    with open(f"/proc/{pid}/stat") as f:
        fields = f.read().rsplit(")", 1)[1].split()
    # Fields 14 and 15 of stat(5), counted after the command name
    return int(fields[11]), int(fields[12])


def proc_status(pid):
    status = {}
    with open(f"/proc/{pid}/status") as f:
        for line in f:
            key, _, value = line.partition(":")
            status[key] = value.split()
    return int(status["VmRSS"][0]), int(status["Threads"][0])


def sockets(port):
    """Map each established connection on the port to its byte counters."""
    out = subprocess.run(
        ["ss", "-tinH", "state", "established", f"( sport = :{port} )"],
        capture_output=True,
        text=True,
        check=False,
    ).stdout
    conns = {}
    key = None
    for line in out.splitlines():
        if not line.strip():
            continue
        if not line[0].isspace():
            fields = line.split()
            key = " ".join(fields[-2:])
            conns[key] = {"bytes_acked": 0, "bytes_received": 0}
        elif key is not None:
            for name, value in BYTES.findall(line):
                conns[key][name] = int(value)
    return conns


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--pid", type=int, required=True)
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--interval", type=float, default=1.0)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()

    start = time.monotonic()
    last_cpu = None
    last_time = None
    last_conns = {}
    with open(args.out, "w") as out:
        out.write(
            "t,wall,cpu_s,cpu_pct,rss_kb,threads,fds,conns,sent_bytes,recv_bytes\n"
        )
        next_sample = start
        while True:
            try:
                utime, stime = proc_stat(args.pid)
                rss_kb, threads = proc_status(args.pid)
                fds = len(os.listdir(f"/proc/{args.pid}/fd"))
            except (FileNotFoundError, ProcessLookupError, KeyError):
                break
            now = time.monotonic()
            cpu = (utime + stime) / CLK_TCK
            pct = (
                100.0 * (cpu - last_cpu) / (now - last_time)
                if last_cpu is not None and now > last_time
                else 0.0
            )
            conns = sockets(args.port)
            sent = sum(
                max(0, c["bytes_acked"] - last_conns.get(k, {}).get("bytes_acked", 0))
                for k, c in conns.items()
            )
            recv = sum(
                max(
                    0,
                    c["bytes_received"]
                    - last_conns.get(k, {}).get("bytes_received", 0),
                )
                for k, c in conns.items()
            )
            out.write(
                f"{now - start:.3f},{time.time():.3f},{cpu:.2f},{pct:.1f},{rss_kb},"
                f"{threads},{fds},{len(conns)},{sent},{recv}\n"
            )
            out.flush()
            last_cpu, last_time, last_conns = cpu, now, conns
            next_sample += args.interval
            time.sleep(max(0.0, next_sample - time.monotonic()))


if __name__ == "__main__":
    main()
