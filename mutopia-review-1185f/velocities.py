#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare the note velocities of two engravings of a piece.

Usage: velocities.py OLD NEW PIECE

OLD and NEW each hold the directory PIECE/ with the MIDI of the piece as
NAME.mid files, NAME-mids.zip archives, or both, as compare.py reads them.
For each pair of files of the same name, prints whether each track has the
same notes (onset in quarter notes and pitch), and the runs of consecutive
notes of a track whose velocity differs, as the onsets of the first and
last note of the run, the number of notes, and the velocities.  Exits with
status 1 when the notes of a track differ or a file lacks its partner.
"""

import importlib.util
import pathlib
import sys
from fractions import Fraction

sys.dont_write_bytecode = True
here = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("compare", here / "compare.py")
compare = importlib.util.module_from_spec(spec)
spec.loader.exec_module(compare)


def varlen(data, i):
    value = 0
    while True:
        byte = data[i]
        i += 1
        value = (value << 7) | (byte & 0x7F)
        if not byte & 0x80:
            return value, i


def tracks(data):
    """Notes of each track, as sorted lists of (onset, pitch, velocity)"""
    length = int.from_bytes(data[4:8], "big")
    division = int.from_bytes(data[12:14], "big")
    result = []
    i = 8 + length
    while i + 8 <= len(data):
        size = int.from_bytes(data[i + 4:i + 8], "big")
        end = i + 8 + size
        if data[i:i + 4] == b"MTrk":
            notes = []
            j, tick, status = i + 8, 0, 0
            while j < end:
                delta, j = varlen(data, j)
                tick += delta
                byte = data[j]
                if byte == 0xFF:
                    n, j = varlen(data, j + 2)
                    j += n
                    continue
                if byte in (0xF0, 0xF7):
                    n, j = varlen(data, j + 1)
                    j += n
                    continue
                if byte & 0x80:
                    status = byte
                    j += 1
                if status & 0xF0 in (0xC0, 0xD0):
                    j += 1
                    continue
                first, second = data[j], data[j + 1]
                j += 2
                if status & 0xF0 == 0x90 and second > 0:
                    notes.append((Fraction(tick, division), first, second))
            result.append(sorted(notes))
        i = end
    return result


def main(argv):
    if len(argv) != 4:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    old_dir, new_dir, piece = pathlib.Path(argv[1]), pathlib.Path(argv[2]), argv[3]
    old_files, new_files = compare.midis(old_dir / piece), compare.midis(new_dir / piece)
    status = 0
    for name in sorted(old_files.keys() | new_files.keys()):
        if name not in old_files or name not in new_files:
            print(f"{name}: only in {'old' if name in old_files else 'new'}")
            status = 1
            continue
        old_tracks, new_tracks = tracks(old_files[name]), tracks(new_files[name])
        if len(old_tracks) != len(new_tracks):
            print(f"{name}: {len(old_tracks)} tracks in old, {len(new_tracks)} in new")
            status = 1
            continue
        changed = 0
        for number, (old, new) in enumerate(zip(old_tracks, new_tracks)):
            if [n[:2] for n in old] != [n[:2] for n in new]:
                print(f"{name} track {number}: the notes differ")
                status = 1
                continue
            runs = []
            for (onset, pitch, v_old), (_, _, v_new) in zip(old, new):
                if v_old == v_new:
                    if runs and runs[-1][-1] is not None:
                        runs[-1].append(None)
                    continue
                if runs and runs[-1][-1] is not None and runs[-1][3:5] == [v_old, v_new]:
                    runs[-1][1] = onset
                    runs[-1][2] += 1
                else:
                    runs.append([onset, onset, 1, v_old, v_new])
            for run in runs:
                first, last, count, v_old, v_new = run[:5]
                changed += count
                print(f"{name} track {number}: {count} notes from {first} to {last}"
                      f" (quarter notes), velocity {v_old} -> {v_new}")
        print(f"{name}: {sum(map(len, old_tracks))} notes, same onsets and pitches"
              f" in every track: {status == 0}, {changed} with another velocity")
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv))
