# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Move the music of each KV525 part into PART.ily (see kv525-ily.sh and kv525-ily26.sh)."""
import pathlib
import sys

d = pathlib.Path(sys.argv[1])


def edit(path, old, new):
    text = path.read_text()
    assert text.count(old) == 1, (path, old)
    path.write_text(text.replace(old, new))


for part in ["violin1", "violin2", "viola", "cello"]:
    ly = d / f"{part}.ly"
    text = ly.read_text()
    music, sep, book = text.partition("\\book {")
    assert sep and text.count("\\book {") == 1
    (d / f"{part}.ily").write_text(music.rstrip("\n") + "\n")
    book = sep + book
    assert book.count("\\iftop {") == 1
    book = book.replace("\\iftop {", "{")
    book = book.replace(f'  \\bookOutputName "{part}"\n', "")
    version = text.splitlines()[0]
    assert version.startswith("\\version ")
    ly.write_text(f'{version}\n\n\\include "{part}.ily"\n\n' + book)
    edit(d / "eine-kleine-nachtmusik-mvt1.ly", f'\\include "{part}.ly"', f'\\include "{part}.ily"')
edit(d / "eine-kleine-nachtmusik-mvt1.ly", "\\iftop \\nomidi \\mvtOne", "\\nomidi \\mvtOne")
edit(d / "eine-kleine-nachtmusik-mvt1.ly", "\\iftop \\unfoldRepeats", "\\unfoldRepeats")
f = d / "functions.ly"
text = f.read_text()
start = text.index("%% Are we in a toplevel file?")
end = text.index("%% Tags the music expression with #'midi")
f.write_text(text[:start] + text[end:])
