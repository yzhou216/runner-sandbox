# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: python3 -I place-warnings.py LOG...
#
# Counts the warnings and errors of each LilyPond run in the build logs of
# pieces engraved with a lilypond wrapper that writes "== lilypond ARGS"
# before each run.  Prints one line per run and message: the paper of the
# run (a4 or let, from its output directory), the score, the count, and
# the message with the directory of its file left out.  Messages before
# the first run, such as those of convert-ly, count under "? ?".

import collections
import re
import sys

MESSAGE = re.compile(r"warning|error|Assertion")

for log in sys.argv[1:]:
    print("==", log)
    counts = collections.Counter()
    run = ("?", "?")
    pending = False
    with open(log, encoding="utf-8", errors="replace") as lines:
        for line in lines:
            line = line.rstrip("\n")
            if line.startswith("== lilypond "):
                pending = True
            if pending:
                # Arguments of the run, over several lines when they hold
                # the text of --evaluate
                output = re.search(r"--output=\S*/(a4|let)/(\S+)", line)
                if output:
                    run = output.groups()
                    counts[run + ("(run)",)] += 0
                    pending = False
            elif MESSAGE.search(line):
                message = re.sub(r"^\S*/([^/ ]+:[0-9]+:[0-9]+:)", r"\1", line)
                counts[run + (message,)] += 1
    for (paper, score, message), count in counts.items():
        if message == "(run)":
            if not any(k[:2] == (paper, score) and k[2] != "(run)" for k in counts):
                print(f"{paper} {score}: no warnings")
        else:
            print(f"{paper} {score}: {count} {message}")
