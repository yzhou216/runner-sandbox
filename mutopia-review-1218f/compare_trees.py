# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare the engravings of pairs of trees.

Usage: python3 compare_trees.py ROOT PIECES OLD:NEW...

ROOT holds a directory per tree, as engrave.sh writes it.  PIECES is a
comma-separated list of pieces.  For each pair and piece, prints whether
each published file, each member of each archive, the metadata, the log,
and the compiled copy are the same, with a diff of the text that differs.
"""

import difflib
import hashlib
import io
import os
import sys
import zipfile


def sha(data):
    return hashlib.sha256(data).hexdigest()[:16]


def members(path):
    with zipfile.ZipFile(path) as z:
        return {i.filename: z.read(i.filename) for i in z.infolist()}


def files_under(root):
    out = {}
    if not os.path.isdir(root):
        return out
    for d, _, fs in os.walk(root):
        for f in fs:
            p = os.path.join(d, f)
            with open(p, "rb") as h:
                out[os.path.relpath(p, root)] = h.read()
    return out


def text_diff(a, b, name, limit=80):
    al = a.decode("utf-8", "replace").splitlines()
    bl = b.decode("utf-8", "replace").splitlines()
    d = list(difflib.unified_diff(al, bl, "old/" + name, "new/" + name, lineterm="", n=1))
    for line in d[:limit]:
        print("      " + line)
    if len(d) > limit:
        print("      ... %d more lines" % (len(d) - limit))


def compare_blobs(label, a, b, name):
    if a is None or b is None:
        print("    %s %s: only in %s" % (label, name, "new" if a is None else "old"))
        return False
    if a == b:
        print("    %s %s: same %s" % (label, name, sha(a)))
        return True
    print("    %s %s: DIFFERS %s -> %s" % (label, name, sha(a), sha(b)))
    if name.endswith(".zip"):
        ma, mb = members_of_bytes(a), members_of_bytes(b)
        for m in sorted(set(ma) | set(mb)):
            compare_blobs(label + " member", ma.get(m), mb.get(m), m)
    elif name.endswith((".ly", ".ily", ".lyi", ".scm", ".log", ".txt", ".svg")):
        text_diff(a, b, name)
    return False


def members_of_bytes(data):
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        return {i.filename: z.read(i.filename) for i in z.infolist()}


def main():
    root, pieces = sys.argv[1], sys.argv[2].split(",")
    for pair in sys.argv[3:]:
        old, new = pair.split(":")
        print("=" * 72)
        print("pair %s -> %s" % (old, new))
        for t in (old, new):
            with open(os.path.join(root, t, "tree.txt")) as h:
                print("  %s: %s" % (t, h.readline().strip()))
        for p in pieces:
            print("  piece %s" % p)
            for kind in ("dist", "ly"):
                fa = files_under(os.path.join(root, old, kind, p))
                fb = files_under(os.path.join(root, new, kind, p))
                if not fa and not fb:
                    print("    %s: none in either" % kind)
                    continue
                same = sum(compare_blobs(kind, fa.get(n), fb.get(n), n) for n in sorted(set(fa) | set(fb)))
                print("    %s: %d of %d files same" % (kind, same, len(set(fa) | set(fb))))
            for kind, ext in (("meta", ".scm"), ("logs", ".log")):
                pa = os.path.join(root, old, kind, p + ext)
                pb = os.path.join(root, new, kind, p + ext)
                a = open(pa, "rb").read() if os.path.exists(pa) else None
                b = open(pb, "rb").read() if os.path.exists(pb) else None
                compare_blobs(kind, a, b, os.path.basename(p) + ext)


if __name__ == "__main__":
    main()
