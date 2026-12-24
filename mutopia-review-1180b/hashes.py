# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: hashes.py PIECEDIR OUT.tsv
#
# Writes the size and SHA-256 of every file of one engraved piece and of
# every member of its zip files, for the build without point-and-click.
import hashlib
import io
import os
import sys
import zipfile


def main():
    piecedir, out = sys.argv[1], sys.argv[2]
    with open(out, "w") as f:
        for name in sorted(os.listdir(piecedir)):
            p = os.path.join(piecedir, name)
            if not os.path.isfile(p):
                continue
            data = open(p, "rb").read()
            print(name, len(data), hashlib.sha256(data).hexdigest(), sep="\t", file=f)
            if name.endswith(".zip"):
                with zipfile.ZipFile(io.BytesIO(data)) as z:
                    for m in sorted(z.namelist()):
                        b = z.read(m)
                        print(f"{name}/{m}", len(b), hashlib.sha256(b).hexdigest(), sep="\t", file=f)


if __name__ == "__main__":
    main()
