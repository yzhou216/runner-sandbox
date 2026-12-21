#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare the notes of the published MIDI of pieces with a new engraving.

Usage: compare.py PUBLISHED NEW LIST OUT

PUBLISHED and NEW each hold a directory per piece, PIECE/, with the MIDI
of the piece as NAME.mid files, NAME-mids.zip archives, or both.  LIST
names the pieces, one per line.  The MIDI files of each piece are paired
by file name and compared with midi-notes.py, which sits beside this
script.  OUT receives the output of each comparison, as PIECE/FILE.txt,
and summary.tsv, with one line per piece: the piece, its status (same,
different, or missing), and the files that differ or lack a partner.  The
summary goes to standard output as well.  The status is 1 when a piece
is not the same, unless the piece is listed in the file named by the
environment variable KNOWN, as a difference that is explained.  The
environment variable OLD_LABEL names PUBLISHED in the output, by default
"published".
"""

import importlib.util
import io
import os
import pathlib
import sys
import zipfile

sys.dont_write_bytecode = True
here = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("midi_notes", here / "midi-notes.py")
midi_notes = importlib.util.module_from_spec(spec)
spec.loader.exec_module(midi_notes)


def midis(directory):
    """MIDI files of a piece as a map from file name to bytes"""
    result = {}
    if not directory.is_dir():
        return result
    for path in sorted(directory.iterdir()):
        if path.name.endswith(".mid"):
            result[path.name] = path.read_bytes()
        elif path.name.endswith("-mids.zip"):
            with zipfile.ZipFile(path) as archive:
                for info in archive.infolist():
                    if info.filename.endswith(".mid"):
                        result[pathlib.PurePath(info.filename).name] = archive.read(info)
    return result


def notes_of(data, scratch):
    scratch.write_bytes(data)
    return midi_notes.notes(str(scratch))


def compare(old, new, label_old, label_new):
    """Text of the comparison of two Counters of notes, and whether they match"""
    out = io.StringIO()
    stdout, sys.stdout = sys.stdout, out
    try:
        only_old, only_new = old - new, new - old
        print(f"notes: {sum(old.values())} in {label_old}, {sum(new.values())} in {label_new}")
        if not only_old and not only_new:
            print("same notes")
        else:
            print(f"only in {label_old}: {sum(only_old.values())}, "
                  f"only in {label_new}: {sum(only_new.values())}")
            for label, diff in ((label_old, only_old), (label_new, only_new)):
                shown = sorted(diff.elements())
                print(f"notes only in {label}: " + "; ".join(midi_notes.show(n) for n in shown))
    finally:
        sys.stdout = stdout
    return out.getvalue(), not (old - new) and not (new - old)


def main(argv):
    if len(argv) != 5:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    published, new, listing, out = (pathlib.Path(a) for a in argv[1:])
    known = set()
    if os.environ.get("KNOWN"):
        known = set(pathlib.Path(os.environ["KNOWN"]).read_text().split())
    label = os.environ.get("OLD_LABEL", "published")
    out.mkdir(parents=True, exist_ok=True)
    scratch = out / ".scratch.mid"
    lines = []
    failed = False
    for piece in listing.read_text().split():
        old_files, new_files = midis(published / piece), midis(new / piece)
        notes = []
        if not old_files or not new_files:
            status = "missing"
            notes.append(f"{label} {len(old_files)}, new {len(new_files)} MIDI files")
        else:
            status = "same"
            for name in sorted(old_files.keys() | new_files.keys()):
                if name not in new_files or name not in old_files:
                    status = "different"
                    notes.append(f"{name} only {label if name in old_files else 'new'}")
                    continue
                text, same = compare(notes_of(old_files[name], scratch),
                                     notes_of(new_files[name], scratch),
                                     label, "new")
                target = out / piece / f"{name}.txt"
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(text)
                if not same:
                    status = "different"
                    notes.append(f"{name}: {text.splitlines()[1]}")
        if status != "same" and piece in known:
            status += " (known)"
        elif status != "same":
            failed = True
        lines.append("\t".join([piece, status, "; ".join(notes)]))
    scratch.unlink(missing_ok=True)
    summary = "\n".join(lines) + "\n"
    (out / "summary.tsv").write_text(summary)
    sys.stdout.write(summary)
    same = sum(1 for line in lines if line.split("\t")[1] == "same")
    print(f"{same} of {len(lines)} pieces have the same notes as the {label} MIDI")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
