# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Compare the notes of engraved MIDI files with the published ones.

Usage: python3 -I compare.py LIST PUB DIST META OUT

For each piece of LIST, it reads the published MIDI in PUB/PIECE, the
engraved MIDI in DIST/PIECE, as NAME.mid or NAME-mids.zip, and the status
in META/PIECE.json.  Each published file is compared with midi-notes.py
against the engraved file of the same name, without the extension, or
else against each engraved file.  It writes OUT/midi.tsv with the piece,
its status, and the verdict, and the output of each comparison to
OUT/midi/PIECE.txt.  It exits with status 1 if a piece did not engrave or
its notes differ.
"""

import json
import pathlib
import subprocess
import sys
import tempfile
import zipfile

NOTES = pathlib.Path(__file__).with_name("midi-notes.py")


def stem(name):
    name = pathlib.PurePath(name).name
    for ext in (".midi", ".mid"):
        if name.endswith(ext):
            return name[: -len(ext)]
    return name


def midis(directory, name):
    single = directory / f"{name}.mid"
    zipped = directory / f"{name}-mids.zip"
    if single.is_file():
        return {name: single.read_bytes()}
    if zipped.is_file():
        with zipfile.ZipFile(zipped) as z:
            return {stem(i.filename): z.read(i) for i in z.infolist() if not i.is_dir()}
    return {}


def compare(old, new, tmp):
    a, b = tmp / "old.mid", tmp / "new.mid"
    a.write_bytes(old)
    b.write_bytes(new)
    done = subprocess.run([sys.executable, "-I", str(NOTES), str(a), str(b)],
                          capture_output=True, text=True)
    return done.returncode == 0, done.stdout


def main(listfile, pub, dist, meta, out):
    out = pathlib.Path(out)
    (out / "midi").mkdir(parents=True, exist_ok=True)
    rows, bad = [], 0
    with tempfile.TemporaryDirectory() as t:
        tmp = pathlib.Path(t)
        for piece in pathlib.Path(listfile).read_text().split():
            name = piece.rsplit("/", 1)[-1]
            try:
                status = json.loads((pathlib.Path(meta) / f"{piece}.json").read_text())["status"]
            except (OSError, ValueError, KeyError):
                status = "missing"
            old = midis(pathlib.Path(pub) / piece, name)
            new = midis(pathlib.Path(dist) / piece, name)
            report, same = [], 0
            for key, data in sorted(old.items()):
                pairs = [key] if key in new else sorted(new)
                found = None
                for other in pairs:
                    ok, text = compare(data, new[other], tmp)
                    report.append(f"== published {key} against engraved {other}\n{text}")
                    if ok:
                        found = other
                        break
                same += found is not None
            if status != "ok":
                verdict = "not engraved"
            elif not old:
                verdict = "no published MIDI"
            elif not new:
                verdict = "no engraved MIDI"
            elif same == len(old):
                verdict = f"same notes ({same} of {len(old)} files)"
            else:
                verdict = f"different ({same} of {len(old)} files the same)"
            bad += not verdict.startswith("same")
            rows.append(f"{piece}\t{status}\t{verdict}")
            target = out / "midi" / f"{piece}.txt"
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text("".join(report))
    (out / "midi.tsv").write_text("piece\tstatus\tMIDI\n" + "\n".join(rows) + "\n")
    print("\n".join(rows))
    print(f"{len(rows) - bad} of {len(rows)} engraved with the published notes")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
