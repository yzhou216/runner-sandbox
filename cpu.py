# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Print the CPU time of a process and all its descendants.

    cpu.py PID

Prints the total in seconds, then the seconds of each process name, as
"total name=seconds ...", with spaces in names replaced by underscores.
Counts user and system time, and that of exited children that a process in
the tree has waited for, from /proc/<pid>/stat.
"""

import os
import sys

root = int(sys.argv[1])
tick = os.sysconf("SC_CLK_TCK")

processes = {}
for entry in os.listdir("/proc"):
    if not entry.isdigit():
        continue
    try:
        with open(f"/proc/{entry}/stat") as stat:
            text = stat.read()
    except OSError:
        continue
    name = text[text.index("(") + 1:text.rindex(")")]
    # Fields from the state on; utime, stime, cutime and cstime are 14 to 17
    fields = text[text.rindex(")") + 2:].split()
    processes[int(entry)] = (int(fields[1]), name, sum(map(int, fields[11:15])))


def in_tree(pid):
    seen = set()
    while pid in processes and pid not in seen:
        if pid == root:
            return True
        seen.add(pid)
        pid = processes[pid][0]
    return False


by_name = {}
for pid, (_, name, ticks) in processes.items():
    if in_tree(pid):
        key = name.replace(" ", "_")
        by_name[key] = by_name.get(key, 0) + ticks / tick

total = sum(by_name.values())
print(f"{total:.2f} " + " ".join(f"{n}={s:.2f}" for n, s in sorted(by_name.items())))
