# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Hand edits of the update of PS-chopin-25-02 to LilyPond 2.26, as its
# message lists them, applied to the output of convert-ly 2.26.0
# Usage: handedits.py FILE...  (edits each file in place)
import re
import sys


def edit(path):
    L = open(path, encoding='utf-8').read().split('\n')
    ifile = '-i.ly' in path

    def find(pred, start=0):
        hits = [i for i in range(start, len(L)) if pred(L[i])]
        return hits

    # Braces after \context Voice = "rechts" and "links", closed after the
    # closing brace of the variable
    for v in ['rechts', 'links']:
        [d] = find(lambda l: l.startswith(f'{v} = \\relative'))
        [c] = [i for i in find(lambda l: l.strip() == f'\\context Voice = "{v}"') if i > d][:1]
        L[c] = L[c] + ' {'
        end = next(i for i in range(c, len(L)) if L[i] == '}')
        L.insert(end + 1, '}')

    # Markups cresc and dim, and their uses in bars 18 and 19
    for m in ['cresc = \\markup { \\italic cresc. }', 'dim = \\markup { \\italic dim. }']:
        [i] = find(lambda l: l == m)
        del L[i]
    for old, new in [('s^\\deprecatedcresc', 's^\\cresc'), ('s^\\deprecateddim', 's^\\dim')]:
        [i] = find(lambda l: old in l)
        L[i] = L[i].replace(old, new)

    # \once\override Score.MetronomeMark with #'transparent on the next line
    [i] = find(lambda l: l.strip().startswith('\\once\\override Score.MetronomeMark ') and l.rstrip().endswith('% no-midi'))
    assert L[i + 1].strip().startswith("#'transparent = ##t \\tempo 2=50")
    indent = L[i][:len(L[i]) - len(L[i].lstrip())]
    L[i:i + 2] = [indent + '\\once\\override Score.MetronomeMark.transparent = ##t \\tempo 2=50 % no-midi']

    # \crescHairpin at the start of bar 41 and before the eighth spacer note
    # of bar 49 in the voice keile
    [k] = find(lambda l: l.startswith('keile = \\relative'))
    [i41] = [i for i in find(lambda l: l.rstrip().endswith('% Takt 41')) if i > k][:1]
    assert L[i41].lstrip().startswith('s s s')
    L.insert(i41, '    \\crescHairpin')
    [i49] = [i for i in find(lambda l: l.rstrip().endswith('% Takt 49')) if i > k][:1]
    assert L[i49].lstrip().startswith('s^\\< s')
    L.insert(i49, '    \\crescHairpin')

    # Alternative fingerings with \parenthesize in the i files
    if ifile:
        while True:
            hits = find(lambda l: l.strip() == '_\\KlammerPaar')
            if not hits:
                break
            i = hits[0]
            assert re.fullmatch(r'_\d%F', L[i - 1].strip())
            t = max(j for j in range(i - 6, i) if L[j].strip() == '#(Text -.4 2 #t)')
            indent = L[i - 1][:len(L[i - 1]) - len(L[i - 1].lstrip())]
            L[i - 1:i + 1] = [indent + '-\\parenthesize ' + L[i - 1].strip()]
            del L[t]
        [d] = find(lambda l: l == 'KlammerPaar = \\markup {')
        assert L[d + 4] == '}'
        del L[d:d + 5]
    open(path, 'w', encoding='utf-8').write('\n'.join(L))


for p in sys.argv[1:]:
    edit(p)
