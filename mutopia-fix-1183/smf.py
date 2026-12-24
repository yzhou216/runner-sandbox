# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Reader of the notes of a Standard MIDI File that, unlike mido, does not
# decode meta events, so that a file with a key signature outside -7 to 7
# sharps, as LilyPond writes for \transposition ais, still reads.


def _vlq(b, i):
    v = 0
    while True:
        c = b[i]
        i += 1
        v = (v << 7) | (c & 0x7F)
        if not c & 0x80:
            return v, i


def notes(data):
    """Ticks per quarter note and the notes of the file as sorted tuples
    (track, channel, note, on, off, velocity), with off -1 for a note
    that does not end."""
    assert data[:4] == b"MThd"
    hlen = int.from_bytes(data[4:8], "big")
    ntrk = int.from_bytes(data[10:12], "big")
    tpq = int.from_bytes(data[12:14], "big")
    i = 8 + hlen
    rows = []
    for ti in range(ntrk):
        while data[i:i + 4] != b"MTrk":
            i += 8 + int.from_bytes(data[i + 4:i + 8], "big")
        n = int.from_bytes(data[i + 4:i + 8], "big")
        b = data[i + 8:i + 8 + n]
        i += 8 + n
        j = t = 0
        status = 0
        on = {}
        while j < len(b):
            d, j = _vlq(b, j)
            t += d
            c = b[j]
            if c == 0xFF:
                ln, j = _vlq(b, j + 2)
                j += ln
                continue
            if c in (0xF0, 0xF7):
                ln, j = _vlq(b, j + 1)
                j += ln
                continue
            if c & 0x80:
                status = c
                j += 1
            kind, ch = status & 0xF0, status & 0x0F
            size = 1 if kind in (0xC0, 0xD0) else 2
            args = b[j:j + size]
            j += size
            if kind == 0x90 and args[1] > 0:
                on.setdefault((ch, args[0]), []).append((t, args[1]))
            elif kind == 0x80 or (kind == 0x90 and args[1] == 0):
                q = on.get((ch, args[0]))
                if q:
                    s, v = q.pop(0)
                    rows.append((ti, ch, args[0], s, t, v))
        for (ch, k), q in on.items():
            for s, v in q:
                rows.append((ti, ch, k, s, -1, v))
    return tpq, sorted(rows)
