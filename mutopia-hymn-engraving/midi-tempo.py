# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Tempo of the MIDI file of each piece against the tempo of its source.

Usage: midi-tempo.py PIECES FTP DIST

For each piece directory in the file PIECES, reads the tempo that the \\midi
block of its .ly file under FTP sets with (ly:make-moment N D), N/D whole
notes a minute, and the tempo events (FF 51 03) of the MIDI files of the
piece under DIST.  Prints one line for each piece with both tempos in
quarter notes a minute, and exits with status 1 if a tempo differs.
"""

import pathlib
import re
import sys

MOMENT = re.compile(r"tempo?WholesPerMinute\s*=\s*#\(ly:make-moment\s+(\d+)\s+(\d+)\s*\)")


def source_bpm(piece):
    """Quarter notes a minute that the source asks for, or None."""
    for ly in sorted(piece.glob("*.ly")):
        match = MOMENT.search(ly.read_text(errors="replace"))
        if match:
            return 4 * int(match[1]) / int(match[2])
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
        expected = source_bpm(pathlib.Path(ftp) / rel)
        if expected is None:
            continue
        midis = sorted((pathlib.Path(dist) / rel).glob("*.mid"))
        found = sorted({bpm for midi in midis for bpm in midi_bpms(midi)})
        ok = bool(midis) and found == [round(expected, 2)]
        status |= not ok
        print(f"{'ok' if ok else 'DIFFERS'} {rel} source={expected:g} midi={found}")
    return status


if __name__ == "__main__":
    sys.exit(main())
