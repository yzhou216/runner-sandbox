# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Compare the files of MussorgskyM/pictures-at-an-exhibition across a rename.

Usage: python3 -I renamed.py NEW OLD ALL

NEW, OLD, and ALL are build trees with dist/ftp and build/meta: NEW after
pictures-at-an-exhibition-all.ly became pictures-at-an-exhibition.ly, OLD
before it with the movements in .ily files (run 50867168516), and ALL
before the movements moved, when the build engraved the whole cycle alone
(run 50807243268).  Prints the member names of each archive of NEW and
OLD, compares each member of NEW with the member of OLD of the same name,
or of the old name for the files of the whole cycle, compares the PDF and
MIDI files of the whole cycle of NEW with those of ALL, and compares the
preview and the header fields of NEW with those of OLD and ALL.
"""

import hashlib
import re
import sys
import zipfile
from pathlib import Path

PIECE = "MussorgskyM/pictures-at-an-exhibition"
BASE = "pictures-at-an-exhibition"


def members(path):
    """Map each member name of a zip file to the SHA-256 of its bytes."""
    with zipfile.ZipFile(path) as z:
        return {n: hashlib.sha256(z.read(n)).hexdigest() for n in z.namelist()}


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def old_name(name):
    """Name that a member of NEW had before the rename."""
    return re.sub(rf"(^|/){BASE}(-[0-9]+)?\.(pdf|mid|ly)$", rf"\1{BASE}-all\2.\3", name)


def compare(label, new, old, rename):
    same = 0
    differ = []
    for name in sorted(new):
        before = old_name(name) if rename else name
        if before not in old:
            differ.append(f"only new: {name}")
        elif new[name] != old[before]:
            differ.append(f"differs: {name} against {before}")
        else:
            same += 1
            if before != name:
                print(f"{label}: {name} is byte for byte {before}")
    used = {old_name(n) if rename else n for n in new}
    differ += [f"only old: {n}" for n in sorted(old) if n not in used]
    print(f"{label}: {same} of {len(new)} members byte for byte the same")
    for line in differ:
        print(f"{label}: {line}")


def header(meta):
    text = Path(meta).read_text(encoding="utf-8")
    m = re.search(r"^ \(header \. (.*)\)$", text, re.MULTILINE)
    return m.group(1) if m else ""


def main():
    new, old, everything = (Path(a) for a in sys.argv[1:4])
    nd, od, ad = (p / "dist/ftp" / PIECE for p in (new, old, everything))
    for suffix in ("a4-pdfs.zip", "let-pdfs.zip", "mids.zip", "lys.zip"):
        n = members(nd / f"{BASE}-{suffix}")
        o = members(od / f"{BASE}-{suffix}")
        print(f"== {BASE}-{suffix}")
        print("new names: " + " ".join(sorted(n)))
        print("old names: " + " ".join(sorted(o)))
        compare(suffix, n, o, rename=True)
    print("== whole cycle against run 50807243268")
    for paper, short in (("a4", "a4"), ("let", "let")):
        a = members(nd / f"{BASE}-{paper}-pdfs.zip")[f"{BASE}.pdf"]
        b = digest(ad / f"{BASE}-{short}.pdf")
        verdict = "byte for byte" if a == b else "differs from"
        print(f"{paper}: {BASE}.pdf {verdict} {BASE}-{short}.pdf of run 50807243268")
    n = members(nd / f"{BASE}-mids.zip")
    a = members(ad / f"{BASE}-mids.zip")
    whole = sorted(k for k in n if re.fullmatch(rf"{BASE}(-[0-9]+)?\.mid", k))
    same = [k for k in whole if a.get(old_name(k)) == n[k]]
    print(f"mids: {len(same)} of {len(whole)} MIDI files of the whole cycle byte for byte those of run 50807243268, of {len(a)} there")
    print("== preview")
    p = digest(nd / f"{BASE}-preview.png")
    print("against run 50867168516: " + ("same" if p == digest(od / f"{BASE}-preview.png") else "differs"))
    print("against run 50807243268: " + ("same" if p == digest(ad / f"{BASE}-preview.png") else "differs"))
    print("== header fields")
    nh = header(new / "build/meta" / f"{PIECE}.scm")
    for label, tree in (("run 50867168516", old), ("run 50807243268", everything)):
        oh = header(tree / "build/meta" / f"{PIECE}.scm")
        print(f"against {label}: " + ("same" if nh == oh else "differs"))
        if nh != oh:
            print(f"  old: {oh}")
            print(f"  new: {nh}")


if __name__ == "__main__":
    main()
