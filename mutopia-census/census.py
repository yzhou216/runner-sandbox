# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Census of the LilyPond messages in the logs of a Mutopia Project build.

Usage: census.py BUILD OUT

BUILD holds logs/ and meta/ as make writes them.  OUT receives:

  pieces.tsv     piece, status, warnings, seconds, compressed pages,
                 programming errors, for every piece
  messages.tsv   normalized message, kind, lines, pieces, examples
  failed.tsv     piece and the first line of its log that names an error
  summary.txt    totals
"""

import collections
import pathlib
import re
import sys

build = pathlib.Path(sys.argv[1])
out = pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)

kind_re = re.compile(r"(programming error|warning|error|fatal error): (.*)")
field_re = re.compile(r"^ \((status|warnings|seconds) \. ([^)]*)\)$", re.M)


def normalize(text):
    text = re.sub(r"`[^']*'", "Q", text)
    text = re.sub(r"\"[^\"]*\"", "Q", text)
    text = re.sub(r"'[^']*'", "Q", text)
    text = re.sub(r"#<[^>]*>", "OBJ", text)
    text = re.sub(r"-?\d+(\.\d+)?", "N", text)
    return text.strip()[:160]


rows = []
messages = collections.defaultdict(lambda: [0, set()])
failed = []
for meta in sorted((build / "meta").rglob("*.scm")):
    piece = str(meta.relative_to(build / "meta"))[: -len(".scm")]
    fields = dict(field_re.findall(meta.read_text(errors="replace")))
    log = build / "logs" / (piece + ".log")
    lines = log.read_text(errors="replace").splitlines() if log.exists() else []
    compressed = sum("compressing over-full page" in line for line in lines)
    programming = sum("programming error:" in line for line in lines)
    first_error = ""
    for line in lines:
        match = kind_re.search(line)
        if not match:
            continue
        kind, text = match.groups()
        key = (normalize(text), kind)
        messages[key][0] += 1
        messages[key][1].add(piece)
        if not first_error and kind in ("error", "fatal error"):
            first_error = line.strip()
    status = fields.get("status", "?")
    if status == "failed":
        if not first_error:
            first_error = next((l.strip() for l in lines if l.strip()), "")
        failed.append((piece, first_error[:300]))
    rows.append(
        (piece, status, fields.get("warnings", "?"), fields.get("seconds", "?"),
         str(compressed), str(programming))
    )

with open(out / "pieces.tsv", "w") as f:
    f.write("piece\tstatus\twarnings\tseconds\tcompressed\tprogramming\n")
    for row in rows:
        f.write("\t".join(row) + "\n")

with open(out / "messages.tsv", "w") as f:
    f.write("message\tkind\tlines\tpieces\texamples\n")
    for (text, kind), (count, pieces) in sorted(
        messages.items(), key=lambda item: -len(item[1][1])
    ):
        examples = " ".join(sorted(pieces)[:6])
        f.write(f"{text}\t{kind}\t{count}\t{len(pieces)}\t{examples}\n")

with open(out / "failed.tsv", "w") as f:
    for piece, line in failed:
        f.write(f"{piece}\t{line}\n")

ok = [r for r in rows if r[1] != "failed"]
warned = [r for r in ok if r[2].isdigit() and int(r[2]) > 0]
with open(out / "summary.txt", "w") as f:
    f.write(f"pieces {len(rows)}\n")
    f.write(f"failed {len(failed)}\n")
    f.write(f"engraved {len(ok)}\n")
    f.write(f"engraved with warnings {len(warned)}\n")
    f.write(f"warning lines in engraved pieces {sum(int(r[2]) for r in warned)}\n")
    f.write(f"engraved with compressed pages {sum(int(r[4]) > 0 for r in ok)}\n")
    f.write(f"engraved with programming errors {sum(int(r[5]) > 0 for r in ok)}\n")
    f.write(f"seconds in all {sum(int(r[3]) for r in rows if r[3].isdigit())}\n")
print((out / "summary.txt").read_text())
