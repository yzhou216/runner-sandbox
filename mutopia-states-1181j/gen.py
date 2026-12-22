# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Write the variant directories of the exact states of PS-chopin-25-02
import sys, difflib, os, re, subprocess
X, S = sys.argv[1], sys.argv[2]
PIECE = 'ChopinFF/O25/PS-chopin-25-02'
LYS = f'ftp/{PIECE}/PS-chopin-25-02-lys'
F = ['a4-chopin-25-02-wfp', 'letter-chopin-25-02-wfp', 'a4-PS-chopin-25-02-i', 'letter-PS-chopin-25-02-i']
def read(k, f):
    return open(f'{X}/S{k}/{f}.ly', encoding='utf-8').read().split('\n')
def hunks(A, B):
    return [o for o in difflib.SequenceMatcher(None, A, B, autojunk=False).get_opcodes() if o[0] != 'equal']
def apply(A, B, pick):
    # Apply to A the hunks of A -> B whose index pick accepts
    out, pos = [], 0
    for n, (tag, i1, i2, j1, j2) in enumerate(hunks(A, B)):
        out += A[pos:i1]
        out += B[j1:j2] if pick(n, A, i2) else A[i1:i2]
        pos = i2
    return out + A[pos:]
def write(name, files, piece=PIECE):
    d = f'{S}/variants/{name}'
    for f, lines in files.items():
        p = f'{d}/{LYS}/{f}.ly' if piece == PIECE else f'{d}/{f}'
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, 'w', encoding='utf-8').write('\n'.join(lines))
    open(f'{d}/pieces.txt', 'w').write(piece + '\n')
for k in [f'{i:02d}' for i in range(5, 23)]:
    write(f'S{k}', {f: read(k, f) for f in F})
# x9a, x9b, x9c: S08 with subsets of the 15 Y-offset entries that S09 lacks
sel = {
    'x9a': {'a4-chopin-25-02-wfp': {0}, 'letter-chopin-25-02-wfp': {0}, 'a4-PS-chopin-25-02-i': {0}, 'letter-PS-chopin-25-02-i': {0}},
    'x9b': {'a4-chopin-25-02-wfp': {0, 1}, 'letter-chopin-25-02-wfp': {0, 1}, 'a4-PS-chopin-25-02-i': {0, 1}, 'letter-PS-chopin-25-02-i': {0, 1}},
    'x9c': {'a4-chopin-25-02-wfp': {0, 1, 2, 3}, 'letter-chopin-25-02-wfp': {0, 1, 2, 3}, 'a4-PS-chopin-25-02-i': {0, 1, 2}, 'letter-PS-chopin-25-02-i': {0, 1, 2}},
}
for name, s in sel.items():
    write(name, {f: apply(read('08', f), read('09', f), lambda n, A, i2, f=f: n in s[f]) for f in F})
# x11: S10 without the calls of Text of commit 11 except those of bars 18 and 19
def not1819(n, A, i2):
    nxt = A[i2]
    return '\\cresc' not in nxt and '\\dim' not in nxt
write('x11', {f: apply(read('10', f), read('11', f), not1819) for f in F})
# x13a: S12 without the overrides of commit 13 except the one before
# "smorz." in the i files and the one after it in a4-chopin-25-02-wfp.ly;
# x13b: except the one after "smorz." in a4-PS-chopin-25-02-i.ly
keep = {
    'x13a': {'a4-PS-chopin-25-02-i': 2, 'letter-PS-chopin-25-02-i': 2, 'a4-chopin-25-02-wfp': 3},
    'x13b': {'a4-PS-chopin-25-02-i': 3},
}
for name, kp in keep.items():
    write(name, {f: apply(read('12', f), read('13', f), lambda n, A, i2, f=f: n != kp.get(f, -1)) for f in F})
# x14: S13 without the call of Dynamik before the p of bar 45 alone
write('x14', {f: apply(read('13', f), read('14', f), lambda n, A, i2, f=f: n == 2 and 'wfp' in f) for f in F})
# x23: S22 with the alternative fingerings in KlammerPaar, as before c960f37a9
os.makedirs(f'{X}/x23', exist_ok=True)
for f in F:
    open(f'{X}/x23/{f}.ly', 'w', encoding='utf-8').write('\n'.join(read('22', f)))
r = subprocess.run(['patch', '--reverse', '--strip=6', f'--directory={X}/x23', f'--input={X}/paren.diff'], capture_output=True, text=True)
print(r.stdout, r.stderr)
write('x23', {f: open(f'{X}/x23/{f}.ly', encoding='utf-8').read().split('\n') for f in F})
# x24: S22 without the call of Dynamik before the chord of bar 68 with the pp
def nodyn68(f):
    A = read('22', f)
    out, dropped = [], 0
    for i, l in enumerate(A):
        nxt = ' '.join(A[i + 1:i + 6])
        if l.strip().startswith('#(Dynamik') and '\\pp' in nxt and 'Takt 68' not in l and '\\arpeggio' in nxt:
            dropped += 1
            continue
        out.append(l)
    print('x24', f, 'dropped', dropped)
    return out
write('x24', {f: nodyn68(f) for f in F})
