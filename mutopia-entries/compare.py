# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Compare two builds of the same pieces.

Usage: python3 -I compare.py OLD NEW LIST

OLD and NEW are checkouts of MutopiaProject/MutopiaProject in which make
engraved the pieces of LIST, one path under ftp/ per line.  For each piece
it compares the names of the files in dist/ftp/PIECE, the names of the
members of each zip archive, the metadata in build/meta/PIECE.json without
the time it took, and the bytes of each file.  It prints one line per
piece, then the differences, and exits 1 when names, members, or metadata
differ.  Files whose bytes differ are listed, with the members that differ
for an archive.
"""

import hashlib
import json
import pathlib
import sys
import zipfile


def files(root, piece):
    d = pathlib.Path(root, "dist/ftp", piece)
    if not d.is_dir():
        return {}
    return {p.relative_to(d).as_posix(): p for p in sorted(d.rglob("*")) if p.is_file()}


def members(path):
    with zipfile.ZipFile(path) as z:
        return {i.filename: i.CRC for i in z.infolist()}


def meta(root, piece):
    p = pathlib.Path(root, "build/meta", piece + ".json")
    if not p.is_file():
        return None
    m = json.loads(p.read_text())
    m.pop("seconds", None)
    return m


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    old, new, listfile = sys.argv[1:4]
    pieces = [line.strip() for line in open(listfile) if line.strip()]
    failed = False
    details = []
    for piece in pieces:
        a, b = files(old, piece), files(new, piece)
        names = sorted(a) == sorted(b)
        zips = [n for n in a if n in b and n.endswith(".zip")]
        same_members = all(sorted(members(a[n])) == sorted(members(b[n])) for n in zips)
        ma, mb = meta(old, piece), meta(new, piece)
        same_meta = ma == mb
        differ = [n for n in a if n in b and digest(a[n]) != digest(b[n])]
        ok = names and same_members and same_meta
        failed |= not ok
        print(f"{piece}\tfiles={len(b)}\tnames={'same' if names else 'DIFF'}"
              f"\tmembers={'same' if same_members else 'DIFF'}"
              f"\tmeta={'same' if same_meta else 'DIFF'}"
              f"\tbytes={'same' if not differ else 'differ: ' + ' '.join(differ)}"
              f"\tstatus={(ma or {}).get('status')}/{(mb or {}).get('status')}")
        if not names:
            details.append(f"{piece}: only old {sorted(set(a) - set(b))}, only new {sorted(set(b) - set(a))}")
        for n in zips:
            za, zb = members(a[n]), members(b[n])
            if sorted(za) != sorted(zb):
                details.append(f"{piece}/{n}: only old {sorted(set(za) - set(zb))}, only new {sorted(set(zb) - set(za))}")
            elif n in differ:
                changed = [m for m in za if za[m] != zb[m]]
                details.append(f"{piece}/{n}: members that differ {changed}")
        if not same_meta:
            keys = sorted(k for k in set(ma or {}) | set(mb or {}) if (ma or {}).get(k) != (mb or {}).get(k))
            details.append(f"{piece}: metadata differs in {keys}: "
                           + "; ".join(f"{k}: {(ma or {}).get(k)!r} -> {(mb or {}).get(k)!r}" for k in keys))
    print()
    print("\n".join(details) if details else "No differences in names, members, or metadata.")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
