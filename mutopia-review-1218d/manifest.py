# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: manifest.py DIST BUILD OUT PIECE...
#
# Writes OUT/manifest.txt with the SHA-256 of every published file of each
# piece and of every member of its zip archives, and copies each piece's
# metadata and log into OUT.
import hashlib
import os
import shutil
import sys
import zipfile

dist, build, out, *pieces = sys.argv[1:]
os.makedirs(out, exist_ok=True)
lines = []
for piece in pieces:
    root = os.path.join(dist, "ftp", piece)
    if not os.path.isdir(root):
        lines.append(f"missing {piece}")
    else:
        for dirpath, _, files in sorted(os.walk(root)):
            for name in sorted(files):
                path = os.path.join(dirpath, name)
                rel = os.path.relpath(path, dist)
                with open(path, "rb") as f:
                    data = f.read()
                lines.append(f"{hashlib.sha256(data).hexdigest()} {len(data)} {rel}")
                if name.endswith(".zip"):
                    with zipfile.ZipFile(path) as z:
                        for info in sorted(z.infolist(), key=lambda i: i.filename):
                            member = z.read(info)
                            lines.append(
                                f"  {hashlib.sha256(member).hexdigest()} {len(member)} {rel}!{info.filename}"
                            )
    flat = piece.replace("/", "__")
    for kind, src in (("meta", f"meta/{piece}.scm"), ("log", f"logs/{piece}.log")):
        path = os.path.join(build, src)
        if os.path.exists(path):
            shutil.copy(path, os.path.join(out, f"{flat}.{kind}"))
with open(os.path.join(out, "manifest.txt"), "w") as f:
    f.write("\n".join(lines) + "\n")
