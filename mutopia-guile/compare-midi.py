# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Compare the MIDI of engraved pieces with the MIDI that mutopiaproject.org
publishes for them.

Usage: python3 -I compare-midi.py MIDI_NOTES PIECES BUILD DIST OUT

MIDI_NOTES is midi-notes.py, PIECES a file with one piece per line, such
as BachJS/BWV582/bwv582, and BUILD and DIST the build and output
directories of the Makefile.  For each piece it reads the status from
BUILD/meta/PIECE.json, takes NAME.mid or the files of NAME-mids.zip from
DIST/ftp/PIECE, downloads the published NAME.mid or NAME-mids.zip, and
compares each pair of files of the same name with midi-notes.py.  It
writes both sets of files under OUT/midi/PIECE, the output of each
comparison to OUT/midi/PIECE/compare.txt, and one line per piece to
OUT/midi.tsv: piece, status, MIDI result, and detail.  The MIDI result
is "same" when every file has the same notes as its published file and
both sides have the same files.
"""

import io
import json
import pathlib
import subprocess
import sys
import urllib.error
import urllib.request
import zipfile

SITE = "https://www.mutopiaproject.org/ftp"


def fetch(url):
    try:
        with urllib.request.urlopen(url, timeout=120) as response:
            return response.read()
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return None
        raise


def unpack(name, data):
    """Map of MIDI file name to bytes for a .mid file or a -mids.zip"""
    if name.endswith(".zip"):
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            return {pathlib.PurePath(info.filename).name: archive.read(info)
                    for info in archive.infolist()
                    if not info.is_dir() and info.filename.lower().endswith((".mid", ".midi"))}
    return {name: data}


def published(piece):
    name = piece.rsplit("/", 1)[-1]
    for file in (f"{name}.mid", f"{name}-mids.zip"):
        data = fetch(f"{SITE}/{piece}/{file}")
        if data is not None:
            return unpack(file, data)
    return {}


def engraved(dist, piece):
    name = piece.rsplit("/", 1)[-1]
    for file in (f"{name}.mid", f"{name}-mids.zip"):
        path = dist / "ftp" / piece / file
        if path.is_file():
            return unpack(file, path.read_bytes())
    return {}


def main(argv):
    midi_notes, pieces, build, dist, out = argv[1], argv[2], *map(pathlib.Path, argv[3:6])
    rows = []
    for piece in pathlib.Path(pieces).read_text().split():
        meta = build / "meta" / f"{piece}.json"
        status = json.loads(meta.read_text())["status"] if meta.is_file() else "missing"
        here = out / "midi" / piece
        old, new = published(piece), engraved(dist, piece)
        for side, files in (("published", old), ("engraved", new)):
            (here / side).mkdir(parents=True, exist_ok=True)
            for file, data in files.items():
                (here / side / file).write_bytes(data)
        report, same, differ = [], [], []
        for file in sorted(set(old) | set(new)):
            if file not in old or file not in new:
                differ.append(file)
                report.append(f"== {file}: only {'engraved' if file in new else 'published'}")
                continue
            done = subprocess.run([sys.executable, "-I", midi_notes,
                                   str(here / "published" / file), str(here / "engraved" / file)],
                                  capture_output=True, text=True)
            report.append(f"== {file}\n{done.stdout}{done.stderr}")
            (same if done.returncode == 0 else differ).append(file)
        (here / "compare.txt").write_text("\n".join(report) + "\n")
        if not old:
            result = "no-published"
        elif not new:
            result = "no-engraved"
        else:
            result = "same" if not differ else "differ"
        detail = f"{len(same)} of {len(set(old) | set(new))} files same"
        if differ:
            detail += "; differ: " + " ".join(differ)
        rows.append((piece, status, result, detail))
        print("\t".join(rows[-1]), flush=True)
    (out / "midi.tsv").write_text("".join("\t".join(row) + "\n" for row in rows))
    engraved_count = sum(1 for row in rows if row[1] == "ok")
    same_count = sum(1 for row in rows if row[1] == "ok" and row[2] == "same")
    print(f"{engraved_count} of {len(rows)} engraved, {same_count} with the same notes as the published MIDI")


if __name__ == "__main__":
    main(sys.argv)
