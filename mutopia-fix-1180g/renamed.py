# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Compare the files of MussorgskyM/pictures-at-an-exhibition across a rename.

Usage: python3 -I renamed.py NEW OLD ALL OLDLABEL ALLLABEL

NEW, OLD, and ALL are build trees with dist/ftp and build/meta: NEW after
pictures-at-an-exhibition-all.ly became pictures-at-an-exhibition.ly, OLD
before it with the movements in .ily files, and ALL before the movements
moved, when the build engraved the whole cycle alone.  OLDLABEL and
ALLLABEL name OLD and ALL in the output.  Prints the member names of each
archive of NEW and OLD, compares each member of NEW with the member of
OLD of the same name, or of the old name for the files of the whole
cycle, compares the PDF and MIDI files of the whole cycle of NEW with
those of ALL, and compares the preview and the header fields of NEW with
those of OLD and ALL.  PDF files that differ are compared again without
the /ID of their trailer, which Ghostscript derives from the name of the
output file.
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


TRAILER_ID = re.compile(rb"/ID \[<[0-9A-Fa-f]*><[0-9A-Fa-f]*>\]")


def without_id(data):
    """SHA-256 of a PDF file without the /ID of its trailer."""
    return hashlib.sha256(TRAILER_ID.sub(b"/ID", data)).hexdigest()


def zipped(path, name):
    with zipfile.ZipFile(path) as z:
        return z.read(name)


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
    old_label, all_label = sys.argv[4:6]
    nd, od, ad = (p / "dist/ftp" / PIECE for p in (new, old, everything))
    for suffix in ("a4-pdfs.zip", "let-pdfs.zip", "mids.zip", "lys.zip"):
        n = members(nd / f"{BASE}-{suffix}")
        o = members(od / f"{BASE}-{suffix}")
        print(f"== {BASE}-{suffix}")
        print("new names: " + " ".join(sorted(n)))
        print("old names: " + " ".join(sorted(o)))
        compare(suffix, n, o, rename=True)
    print(f"== whole cycle against {old_label} and {all_label}")
    for paper in ("a4", "let"):
        a = zipped(nd / f"{BASE}-{paper}-pdfs.zip", f"{BASE}.pdf")
        for label, b, bname in (
            (old_label, zipped(od / f"{BASE}-{paper}-pdfs.zip", f"{BASE}-all.pdf"), f"{BASE}-all.pdf"),
            (all_label, (ad / f"{BASE}-{paper}.pdf").read_bytes(), f"{BASE}-{paper}.pdf"),
        ):
            if a == b:
                verdict = "byte for byte"
            elif without_id(a) == without_id(b):
                verdict = f"differs only in the /ID of the trailer ({len(a)} and {len(b)} bytes) from"
            else:
                verdict = "differs from"
            print(f"{paper}: {BASE}.pdf {verdict} {bname} of {label}")
    n = members(nd / f"{BASE}-mids.zip")
    a = members(ad / f"{BASE}-mids.zip")
    whole = sorted(k for k in n if re.fullmatch(rf"{BASE}(-[0-9]+)?\.mid", k))
    same = [k for k in whole if a.get(old_name(k)) == n[k]]
    print(f"mids: {len(same)} of {len(whole)} MIDI files of the whole cycle byte for byte those of {all_label}, of {len(a)} there")
    print("== preview")
    p = digest(nd / f"{BASE}-preview.png")
    print(f"against {old_label}: " + ("same" if p == digest(od / f"{BASE}-preview.png") else "differs"))
    print(f"against {all_label}: " + ("same" if p == digest(ad / f"{BASE}-preview.png") else "differs"))
    print("== header fields")
    nh = header(new / "build/meta" / f"{PIECE}.scm")
    for label, tree in ((old_label, old), (all_label, everything)):
        oh = header(tree / "build/meta" / f"{PIECE}.scm")
        print(f"against {label}: " + ("same" if nh == oh else "differs"))
        if nh != oh:
            print(f"  old: {oh}")
            print(f"  new: {nh}")


if __name__ == "__main__":
    main()
