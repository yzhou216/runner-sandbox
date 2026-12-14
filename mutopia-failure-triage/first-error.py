# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Print the first real error of the log of each piece.

Usage: python3 -I first-error.py LIST LOGS

LIST holds one piece a line, such as BachJS/BWV582/Passacaglia, and LOGS is
the directory of the logs that engrave-piece.sh writes, LOGS/PIECE.log.  For
each piece it prints a line PIECE<TAB>SIGNATURE<TAB>DETAIL, where SIGNATURE
is the first error with paths, line numbers, and names taken out, and DETAIL
is the error as it stands, without the path of the scratch copy.
"""

import re
import sys

LOC = re.compile(r"(?:[^\s:]*\.(?:ly|ily|lyi|scm)|/[^\s:]*):\d+:\d+: ")
SCRATCH = re.compile(r"/home/runner/work/_temp/[^\s/]+/tmp\.[^\s/]+/ly/")

# Messages of Guile that follow "Guile signaled an error"
GUILE = re.compile(
    r"^(Unbound variable: .*|In procedure .*|Wrong .*|Syntax error:.*|"
    r"Throw to key .*|No applicable method .*|no code for module .*|"
    r"format: .*|invalid character .*|.*: Wrong type .*)"
)


def strip(line):
    return LOC.sub("", SCRATCH.sub("", line)).strip()


def normalize(sig):
    sig = re.sub(r"`[^']*'", "`X'", sig)
    sig = re.sub(r'"[^"]*"', '"X"', sig)
    sig = re.sub(r"#<[^>]*>", "#<X>", sig)
    sig = re.sub(r"\(define [^ ]+ .*\)", "(define X ...)", sig)
    sig = re.sub(r"\(_ \".*", "(_ ...)", sig)
    sig = re.sub(r"line \d+: \d+ ", "line N: PID ", sig)
    return sig


def first_error(lines):
    """First error of a log as (signature, detail)"""
    for i, raw in enumerate(lines):
        line = strip(raw)
        if "Traceback (most recent call last)" in raw:
            last = next((l.strip() for l in lines[i + 1:]
                         if re.match(r"^\w+(Error|Exception)\b", l)), "?")
            return "convert-ly crashed: " + normalize(last), last
        if "convert-ly" in raw and "error:" in raw:
            msg = raw.split("error:", 1)[1].strip()
            if "Invalid version string" in msg:
                return 'convert-ly: Invalid version string "X"', strip(msg)
            if "Error while converting" in msg:
                reason = next((m.group(1) for l in reversed(lines[max(0, i - 12):i])
                               for m in [re.match(r"Not smart enough to convert (.*?)\.?$", l)]
                               if m), "?")
                return f"convert-ly: Error while converting ({reason})", msg
            return "convert-ly: " + normalize(strip(msg)), strip(msg)
        if raw.startswith(("no \\version statement", "no file to engrave", "LilyPond wrote no PDF")):
            return raw.strip(), raw.strip()
        m = re.search(r"(Aborted|Segmentation fault)\s+\(core dumped\)", raw)
        if m:
            return "LilyPond crashed: " + m.group(1), strip(raw)
        if (re.search(r"(?<!programming )error: ", line) and "failed files" not in line
                and not line.startswith("Fontconfig error:")):
            msg = re.sub(r"^.*?((?:fatal )?error: )", r"\1", line)
            if "Guile signaled an error" in msg:
                j = next((j for j in range(i + 1, min(i + 12, len(lines)))
                          if GUILE.match(strip(lines[j]))), None)
                if j is None:
                    return "Guile: ?", ""
                guile = strip(lines[j])
                if guile.endswith(":") and j + 1 < len(lines):
                    guile += " " + strip(lines[j + 1])
                return "Guile: " + normalize(guile), guile
            return normalize(msg), msg
        if raw.startswith("Unbound variable: ") or "In procedure " in raw:
            rest = strip(lines[i + 1]) if i + 1 < len(lines) else ""
            msg = strip(raw) + (" " + rest if rest else "")
            return "Guile: " + normalize(msg), msg
    # Only programming errors, which do not stop LilyPond on their own
    prog = next((strip(l) for l in lines if "programming error:" in l), None)
    if prog:
        msg = re.sub(r"^.*?programming error: ", "programming error: ", prog)
        return normalize(msg), msg
    return "no error message", ""


def main():
    listing, logs = sys.argv[1:3]
    with open(listing, encoding="utf-8") as f:
        pieces = [l.strip() for l in f if l.strip()]
    for piece in pieces:
        try:
            with open(f"{logs}/{piece}.log", encoding="utf-8", errors="replace") as f:
                lines = f.read().splitlines()
        except FileNotFoundError:
            print(f"{piece}\tno log\t")
            continue
        sig, detail = first_error(lines)
        print(f"{piece}\t{sig}\t{detail}")


main()
