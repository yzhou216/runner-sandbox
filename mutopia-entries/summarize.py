# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Summarize the engraving of a list of pieces.

Usage: python3 -I summarize.py LIST EXPECTED OUT

Run it at the root of a checkout of MutopiaProject/MutopiaProject in which
make engraved the pieces of LIST, one path under ftp/ per line, optionally
followed by other words.  It writes to OUT/summary.txt the status of each
piece, the files of dist/ftp/PIECE with their sizes, the members of each
zip archive, and the fonts of the A4 PDFs as pdffonts gives them when it is
on the PATH.  It exits 1 when a piece that EXPECTED does not list did not
engrave.
"""

import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import zipfile


def fonts(pdf):
    out = subprocess.run(["pdffonts", str(pdf)], capture_output=True, text=True).stdout
    return sorted({line.split()[0] for line in out.splitlines()[2:] if line.strip()})


def a4_fonts(path):
    if path.suffix == ".pdf":
        return {path.name: fonts(path)}
    with tempfile.TemporaryDirectory() as tmp, zipfile.ZipFile(path) as z:
        z.extractall(tmp)
        return {n: fonts(pathlib.Path(tmp, n)) for n in sorted(z.namelist()) if n.endswith(".pdf")}


def main():
    listfile, expectedfile, out = sys.argv[1:4]
    pieces = [line.split()[0] for line in open(listfile) if line.strip()]
    expected = {line.strip() for line in open(expectedfile) if line.strip()}
    pdffonts = shutil.which("pdffonts") is not None
    lines, unexpected = [], []
    for piece in pieces:
        meta = pathlib.Path("build/meta", piece + ".json")
        status = json.loads(meta.read_text()).get("status") if meta.is_file() else "missing"
        if status != "ok" and piece not in expected:
            unexpected.append(piece)
        lines.append(f"{status} {piece}")
        d = pathlib.Path("dist/ftp", piece)
        for p in sorted(d.rglob("*")) if d.is_dir() else []:
            if not p.is_file():
                continue
            lines.append(f"  {p.relative_to(d).as_posix()} {p.stat().st_size}")
            if p.suffix == ".zip":
                with zipfile.ZipFile(p) as z:
                    lines.extend(f"    {i.filename} {i.file_size}" for i in z.infolist())
            if pdffonts and p.name.endswith((".pdf", "-pdfs.zip")) and "-a4" in p.name:
                lines.extend(f"    fonts of {n}: {' '.join(f)}" for n, f in a4_fonts(p).items())
    ok = sum(1 for line in lines if line.startswith("ok "))
    lines.insert(0, f"{ok} of {len(pieces)} engraved; failed outside {expectedfile}: {' '.join(unexpected) or 'none'}")
    pathlib.Path(out).mkdir(parents=True, exist_ok=True)
    pathlib.Path(out, "summary.txt").write_text("\n".join(lines) + "\n")
    print("\n".join(line for line in lines if not line.startswith("    ")))
    sys.exit(1 if unexpected else 0)


if __name__ == "__main__":
    main()
