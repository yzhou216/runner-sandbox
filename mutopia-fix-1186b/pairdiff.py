#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare the engravings of pair.sh.

Usage: pairdiff.py OUT

OUT holds before/ and after/, each with dist/ and build/, and OUT.pieces
names the pieces.  For each piece, prints the files that only one side
has, and for each PDF that both have, at each paper size, the page count
and the pages whose pixels at 100 dpi differ; for each MIDI file that
both have, whether the notes are the same, with midi-notes.py; and the
warnings of the log of each side, without the line and column numbers,
where they differ.  Extracts each PDF of a side that differs from the
other side into OUT/pdf/SIDE and lists its differing pages, or all its
pages if the other side lacks it, in OUT/pages.tsv as lines of a path,
a first page, and a last page, at most four pages each, for the scan.
"""

import collections
import importlib.util
import pathlib
import re
import sys
import zipfile

import pymupdf

sys.dont_write_bytecode = True
here = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("midi_notes", here / "midi-notes.py")
midi_notes = importlib.util.module_from_spec(spec)
spec.loader.exec_module(midi_notes)


def files(side, piece):
    """Files of a piece as a map from name to bytes, archives unpacked"""
    result = {}
    root = side / "dist" / "ftp" / piece
    if not root.is_dir():
        return result
    for path in sorted(root.iterdir()):
        if path.suffix == ".zip":
            with zipfile.ZipFile(path) as archive:
                for info in archive.infolist():
                    if not info.is_dir():
                        result[f"{path.name}/{info.filename}"] = archive.read(info)
        elif path.is_file():
            result[path.name] = path.read_bytes()
    return result


def pages(data):
    doc = pymupdf.open(stream=data, filetype="pdf")
    return [p.get_pixmap(dpi=100, colorspace=pymupdf.csGRAY).samples for p in doc]


def warnings(side, piece):
    log = side / "build" / "logs" / f"{piece}.log"
    if not log.is_file():
        return collections.Counter(["missing log"])
    run = ""
    found = collections.Counter()
    for line in log.read_text(errors="replace").splitlines():
        if line.startswith("### run "):
            run = line.split()[2]
            continue
        if re.search(r"warning|error|Assertion|compress|failed", line):
            found[run + " " + re.sub(r":\d+:\d+:", ":", re.sub(r"^.*/", "", line))] += 1
    return found


def main(out):
    out = pathlib.Path(out)
    before, after = out / "before", out / "after"
    scratch = out / "scratch.mid"
    (out / "pdf").mkdir(parents=True, exist_ok=True)
    todo = []

    def keep(side, piece, name, data, numbers):
        if not numbers:
            return
        target = out / "pdf" / side / piece / name.replace("/", "_")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        runs = []
        for n in numbers:
            if runs and n == runs[-1][1] + 1 and n - runs[-1][0] < 4:
                runs[-1][1] = n
            else:
                runs.append([n, n])
        todo.extend(f"{target}\t{first}\t{last}" for first, last in runs)

    for piece in pathlib.Path(f"{out}.pieces").read_text().split():
        print(f"== {piece}")
        a, b = files(before, piece), files(after, piece)
        for name in sorted(set(a) - set(b)):
            print(f"only before: {name}")
        for name in sorted(set(b) - set(a)):
            print(f"only after: {name}")
        for side, fs, other in (("before", a, b), ("after", b, a)):
            for name, data in fs.items():
                if name.endswith(".pdf") and name not in other:
                    keep(side, piece, name, data, range(1, len(pages(data)) + 1))
        for name in sorted(set(a) & set(b)):
            if name.endswith(".pdf"):
                pa, pb = pages(a[name]), pages(b[name])
                diff = [i + 1 for i in range(min(len(pa), len(pb))) if pa[i] != pb[i]]
                state = "same pages" if not diff and len(pa) == len(pb) else \
                    f"pages {len(pa)} -> {len(pb)}, differing: {diff}"
                print(f"pdf {name}: {state}")
                keep("before", piece, name, a[name], diff + list(range(len(pb) + 1, len(pa) + 1)))
                keep("after", piece, name, b[name], diff + list(range(len(pa) + 1, len(pb) + 1)))
            elif name.endswith(".mid") or name.endswith(".midi"):
                if a[name] == b[name]:
                    print(f"midi {name}: same bytes")
                    continue
                scratch.write_bytes(a[name])
                na = midi_notes.notes(str(scratch))
                scratch.write_bytes(b[name])
                nb = midi_notes.notes(str(scratch))
                if na == nb:
                    print(f"midi {name}: same notes ({sum(na.values())}), other bytes differ")
                else:
                    print(f"midi {name}: {sum((na - nb).values())} notes only before, "
                          f"{sum((nb - na).values())} only after")
                    for label, d in (("before", na - nb), ("after", nb - na)):
                        print(f"  only {label}: " + "; ".join(midi_notes.show(n) for n in sorted(d.elements())[:40]))
        wa, wb = warnings(before, piece), warnings(after, piece)
        if wa == wb:
            print(f"warnings: same ({sum(wa.values())})")
        else:
            print(f"warnings: {sum(wa.values())} before, {sum(wb.values())} after")
            for w in sorted(set(wa) | set(wb)):
                if wa[w] != wb[w]:
                    print(f"  {wa[w]} -> {wb[w]}: {w}")
    (out / "pages.tsv").write_text("".join(line + "\n" for line in todo))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__.strip())
    main(sys.argv[1])
