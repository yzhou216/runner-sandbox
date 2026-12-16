# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Tempo of the MIDI files of each piece against the tempo of its source.

Usage: midi-tempo.py PIECES FTP DIST

For each piece directory in the file PIECES, reads the tempo in the Q:
field of the ABC source that its .ly file under FTP keeps in comments, the
tempo that its \\midi block sets with (ly:make-moment N D) or
(ly:make-moment N/D), N/D whole notes a minute, and the tempo events
(FF 51 03) of the MIDI files of the piece under DIST.  Prints one line for
each piece with the three tempos in quarter notes a minute, and exits with
status 1 unless every MIDI file of every piece has the tempo of the Q:
field and the .ly file sets the same.
"""

import pathlib
import re
import sys

MOMENT = re.compile(r"tempo?WholesPerMinute\s*=\s*#\(ly:make-moment\s+(\d+)(?:\s+|/)(\d+)\s*\)")
ABC = re.compile(r"^%Q:1/4=(\d+)\s*$", re.MULTILINE)


def ly_texts(piece):
    """Text of each .ly file of a piece."""
    return [ly.read_text(errors="replace") for ly in sorted(piece.glob("*.ly"))]


def file_bpm(texts):
    """Quarter notes a minute that the \\midi block sets, or None."""
    for text in texts:
        match = MOMENT.search(text)
        if match:
            return 4 * int(match[1]) / int(match[2])
    return None


def abc_bpm(texts):
    """Quarter notes a minute in the Q: field of the ABC source, or None."""
    for text in texts:
        match = ABC.search(text)
        if match:
            return float(match[1])
    return None


def midi_bpms(midi):
    """Quarter notes a minute of each tempo event of a MIDI file."""
    data = midi.read_bytes()
    bpms = []
    start = 0
    while (i := data.find(b"\xff\x51\x03", start)) >= 0:
        usec = int.from_bytes(data[i + 3 : i + 6], "big")
        bpms.append(round(60_000_000 / usec, 2))
        start = i + 6
    return bpms


def main():
    pieces, ftp, dist = sys.argv[1:4]
    status = 0
    for line in pathlib.Path(pieces).read_text().split():
        rel = line.removeprefix("ftp/")
        texts = ly_texts(pathlib.Path(ftp) / rel)
        abc = abc_bpm(texts)
        set_by_file = file_bpm(texts)
        midis = sorted((pathlib.Path(dist) / rel).glob("*.mid"))
        found = sorted({bpm for midi in midis for bpm in midi_bpms(midi)})
        ok = abc is not None and bool(midis) and found == [round(abc, 2)] and set_by_file == abc
        status |= not ok
        print(
            f"{'ok' if ok else 'DIFFERS'} {rel} abc={abc if abc is None else f'{abc:g}'}"
            f" file={set_by_file if set_by_file is None else f'{set_by_file:g}'} midi={found}"
        )
    return status


if __name__ == "__main__":
    sys.exit(main())
