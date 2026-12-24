# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Count the kept contacts of head reports by paper and class, with each
# curve labeled tie when the note token at its nearest note head carries
# or follows a ~, and slur otherwise.
import sys, csv, collections, os, re

tree = sys.argv[2]


def token_has_tie(src):
    p = src.split(":")
    if len(p) < 3 or src.startswith("/nix/"):
        return False
    path, line, col = p[0], int(p[1]), int(p[2])
    f = os.path.join(tree, path)
    if not os.path.exists(f):
        return False
    lines = open(f, encoding="utf-8", errors="replace").read().splitlines()
    if line - 1 >= len(lines):
        return False
    s = lines[line - 1]
    rest = s[col:]
    m = re.match(r"[^\s|]*", rest)
    tok = m.group(0) if m else ""
    before = s[:col].rstrip()
    return "~" in tok or before.endswith("~") or rest.lstrip(tok).lstrip().startswith("~")


def cls(r):
    out = []
    for c, src in ((r["clsA"], r["srcA"]), (r["clsB"], r["srcB"])):
        if c == "curve":
            c = "tie" if token_has_tie(src) else "slur"
        out.append(c)
    return "x".join(sorted(out))


cnt = collections.Counter()
for r in csv.DictReader(open(sys.argv[1]), delimiter="\t"):
    paper = "a4" if "-a4-" in r["key"] else "let"
    cat = r["cat"]
    if cat.startswith("x:"):
        cat = cls(r)
    cnt[(cat, paper)] += 1
cats = sorted({c for c, _ in cnt}, key=lambda c: -(cnt[(c, "a4")] + cnt[(c, "let")]))
print(os.path.basename(sys.argv[1])[:-4] + ": " + "; ".join(f"{c} {cnt[(c, 'a4')]}/{cnt[(c, 'let')]}" for c in cats))
