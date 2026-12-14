<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: comparing the notes of two MIDI files

[mutopia/midi-notes.py](mutopia/midi-notes.py) compares the pitches and
onsets, in quarter notes, of two standard MIDI files, such as the MIDI that
mutopiaproject.org publishes for a piece and the MIDI of a new engraving.  It
needs only the Python standard library.  Copy it into a session with:

```sh
git fetch --depth 1 origin mutopia/2026-12-14-midi-compare
git checkout FETCH_HEAD -- mutopia/midi-notes.py
```

`midi-notes.py OLD NEW` prints the number of notes of each file and the notes
that only one has, says whether every difference is an octave shift, and
exits with 0 when the notes are the same.  The published MIDI of a piece is at
`https://www.mutopiaproject.org/ftp/PIECE/NAME.mid`, or in `NAME-mids.zip` for
a piece with several.
