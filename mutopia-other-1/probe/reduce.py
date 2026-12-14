#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Reduce a LilyPond input that makes LilyPond fail in a given way.

Usage: reduce.py INPUT PATTERN OUTPUT SECONDS

INPUT is a LilyPond file, with the files it includes next to it, which
are inlined first.  PATTERN is text of the output of LilyPond that marks
the failure.  Removes lines, then words of lines, with the ddmin method of
Zeller, as long as LilyPond still prints PATTERN, for at most SECONDS
seconds, and writes the smallest input found to OUTPUT.
"""

import os
import re
import subprocess
import sys
import tempfile
import time

src, pattern, dst, seconds = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4])
deadline = time.monotonic() + seconds
work = tempfile.mkdtemp()
tests = 0


def inline(path):
    out = []
    for line in open(path, encoding="utf-8"):
        m = re.match(r'\s*\\include\s+"([^"]+)"', line)
        if m and os.path.exists(os.path.join(os.path.dirname(path), m.group(1))):
            out += inline(os.path.join(os.path.dirname(path), m.group(1)))
        elif line.strip() and not line.lstrip().startswith("%"):
            out.append(line.rstrip("\n"))
    return out


def fails(lines):
    global tests
    tests += 1
    path = os.path.join(work, "test.ly")
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    try:
        run = subprocess.run(
            ["lilypond", "--loglevel=ERROR", "-dno-point-and-click",
             "--output=" + os.path.join(work, "out"), path],
            stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
    except subprocess.TimeoutExpired:
        return False
    return pattern in run.stdout + run.stderr


def ddmin(units, test):
    n = 2
    while len(units) >= 2 and time.monotonic() < deadline:
        size = -(-len(units) // n)
        parts = [units[i:i + size] for i in range(0, len(units), size)]
        for i in range(len(parts)):
            rest = [u for j, p in enumerate(parts) if j != i for u in p]
            if time.monotonic() >= deadline:
                return units
            if test(rest):
                units, n = rest, max(n - 1, 2)
                break
        else:
            if n >= len(units):
                break
            n = min(2 * n, len(units))
    return units


lines = inline(src)
if not fails(lines):
    sys.exit("the input does not fail")
lines = ddmin(lines, fails)
words = [(i, w) for i, line in enumerate(lines) for w in line.split()]


def join(units):
    by_line = {}
    for i, w in units:
        by_line.setdefault(i, []).append(w)
    return [" ".join(by_line[i]) for i in sorted(by_line)]


words = ddmin(words, lambda units: fails(join(units)))
result = join(words)
with open(dst, "w", encoding="utf-8") as f:
    f.write("\n".join(result) + "\n")
print(f"{tests} runs, {len(result)} lines")
