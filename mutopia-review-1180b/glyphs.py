# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""glyphs.py PDF... : census of glyphs.

Prints, per PDF, the count of each music glyph by name (fonts named
Emmentaler, feta, or parmesan) and of each word of the text fonts, as
lines "PDF<TAB>kind<TAB>name<TAB>count".  Glyph ids map to names through
the charset of the embedded CFF font, or the glyph order of an OpenType
font.
"""
import io, re, sys
from collections import Counter
import pymupdf
from fontTools.cffLib import CFFFontSet
from fontTools.ttLib import TTFont

MUSIC = re.compile(r'emmentaler|feta|parmesan', re.I)


def glyph_names(doc, xref):
    name, ext, typ, buf = doc.extract_font(xref)
    try:
        if ext == 'cff':
            cff = CFFFontSet()
            cff.decompile(io.BytesIO(buf), None)
            return list(cff[cff.fontNames[0]].charset)
        f = TTFont(io.BytesIO(buf))
        return f.getGlyphOrder()
    except Exception as e:
        return None


def census(path):
    doc = pymupdf.open(path)
    music, words = Counter(), Counter()
    cache = {}
    for page in doc:
        fonts = {f[3].split('+')[-1]: f[0] for f in page.get_fonts(full=True)}
        for span in page.get_texttrace():
            font = span['font']
            if MUSIC.search(font):
                xref = fonts.get(font) or next((x for n, x in fonts.items() if n.endswith(font) or font.endswith(n)), None)
                if xref not in cache:
                    cache[xref] = glyph_names(doc, xref) if xref else None
                names = cache[xref]
                for c in span['chars']:
                    gid = c[1]
                    n = names[gid] if names and 0 <= gid < len(names) else f'gid{gid}'
                    music[('feta-alphabet' if 'alphabet' in font.lower() else 'music') + ':' + n] += 1
            else:
                text = ''.join(chr(c[0]) for c in span['chars'] if c[0] != 65533)
                for w in text.split():
                    words[w] += 1
    return music, words


for path in sys.argv[1:]:
    music, words = census(path)
    for (k, n) in sorted(music.items()):
        print(f'{path}\tglyph\t{k}\t{n}')
    for (k, n) in sorted(words.items()):
        print(f'{path}\tword\t{k}\t{n}')
