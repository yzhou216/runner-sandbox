# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Explains two closures from the registration files of closureInfo.

Prints the path count and NAR size of each, the largest paths of the
candidate, the size of what only the base holds, and for each name
pattern given, the paths of the candidate that match it, their direct
referrers, and the shortest chain of references from the root.

Usage: closure-why.py <base info> <base root> <cand info> <cand root> <pattern>...
"""

import collections
import re
import sys


def load(info):
    """Reads a registration file into sizes and references by path."""
    lines = open(f"{info}/registration").read().split("\n")
    sizes, refs = {}, {}
    i = 0
    while i < len(lines) and lines[i]:
        path, size, count = lines[i], int(lines[i + 2]), int(lines[i + 4])
        sizes[path] = size
        refs[path] = [r for r in lines[i + 5 : i + 5 + count] if r != path]
        i += 5 + count
    return sizes, refs


def name(path):
    return re.sub(r"^/nix/store/[a-z0-9]{32}-", "", path)


def chain(refs, root, target):
    """Shortest chain of references from root to target."""
    prev = {root: None}
    queue = collections.deque([root])
    while queue:
        p = queue.popleft()
        if p == target:
            out = []
            while p:
                out.append(name(p))
                p = prev[p]
            return " -> ".join(reversed(out))
        for r in refs[p]:
            if r not in prev:
                prev[r] = p
                queue.append(r)
    return "unreachable"


def mib(n):
    return f"{n / 2**20:.1f} MiB"


base_info, base_root, cand_info, cand_root, *patterns = sys.argv[1:]
base_sizes, _ = load(base_info)
sizes, refs = load(cand_info)
referrers = collections.defaultdict(list)
for p, rs in refs.items():
    for r in rs:
        referrers[r].append(p)

for label, s in (("base", base_sizes), ("candidate", sizes)):
    total = sum(s.values())
    print(f"{label}: {len(s)} store paths, NAR size {total} bytes ({mib(total)})")
gone = set(base_sizes) - set(sizes)
added = set(sizes) - set(base_sizes)
print(f"only in base: {len(gone)} paths, {mib(sum(base_sizes[p] for p in gone))}")
print(f"only in the candidate: {len(added)} paths, {mib(sum(sizes[p] for p in added))}")
print()
print("Largest paths only in base:")
for p in sorted(gone, key=lambda p: -base_sizes[p])[:15]:
    print(f"  {mib(base_sizes[p]):>11}  {name(p)}")
print()
print("Largest paths of the candidate:")
for p in sorted(sizes, key=lambda p: -sizes[p])[:20]:
    print(f"  {mib(sizes[p]):>11}  {name(p)}")
for pattern in patterns:
    print()
    print(f"Candidate paths matching {pattern}:")
    matches = [p for p in sizes if re.match(pattern, name(p))]
    if not matches:
        print("  none")
    for p in sorted(matches):
        print(f"  {name(p)} ({mib(sizes[p])})")
        print(f"    referrers: {', '.join(sorted(name(r) for r in referrers[p])) or 'none'}")
        print(f"    chain: {chain(refs, cand_root, p)}")
