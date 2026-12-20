# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: python3 -I fae-comments.py DIR
# Removes from the four score files of PS-chopin-25-02 in DIR (old syntax)
# the comment lines that concern only fixed-alignment-extra-space: the
# commented-out entries marked "ohne Zeilen-Korrektur" and the German and
# English paragraphs of the header that describe the key and how to swap
# those entries for the ones marked "mit Zeilen-Korrektur".  Fails unless
# each pattern matches the expected number of times, and if any mention of
# the key is left.
import re
import sys

counts = {"a4-chopin-25-02-wfp.ly": 7, "a4-PS-chopin-25-02-i.ly": 7,
          "letter-chopin-25-02-wfp.ly": 8, "letter-PS-chopin-25-02-i.ly": 6}
entry = r"^[ \t]*%#'\(\(fixed-alignment-extra-space \. -?[0-9.]+\)\)[ \t]*% ohne Zeilen-Korrektur[ \t]*\n"
german = (r"^% Da bei allen Zeilenwechseln ohnehin schon eine Festlegung der\n"
          r"(?:%.*\n)*?%     % ohne Zeilen-Korrektur\n")
english = (r"^% Since I've determined the height for each System-line with:\n"
           r"(?:%.*\n)*?%     % ohne Zeilen-Korrektur\n")
total = 0
for name, expected in counts.items():
    path = f"{sys.argv[1]}/{name}"
    text = open(path, encoding="utf-8").read()
    text, n = re.subn(entry, "", text, flags=re.M)
    if n != expected:
        sys.exit(f"{name}: {n} entries, expected {expected}")
    total += n
    for what, pattern, lines in (("German", german, 18), ("English", english, 16)):
        m = list(re.finditer(pattern, text, flags=re.M))
        if len(m) != 1 or m[0].group(0).count("\n") != lines:
            sys.exit(f"{name}: {what} paragraph not found once with {lines} lines")
        text = text[: m[0].start()] + text[m[0].end():]
    if "fixed-alignment" in text or "ohne Zeilen" in text:
        sys.exit(f"{name}: a mention of the key is left")
    open(path, "w", encoding="utf-8").write(text)
print(f"removed {total} entries and 2 paragraphs from each file")
