# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Compare the MIDI files of a build with those the archive published.

Usage: pubmidi.py PUBDIR BUILTDIR

Each directory holds the .mid files of one piece.  Files are matched by
the part of the name after the common stem (NAME.mid, NAME-1.mid, ...),
so that LWV56Psyche-3.mid matches lwv56-3.mid.  Prints one line per pair
with the result of midi-notes.py, and the files without a partner.
"""
import os
import subprocess
import sys

here = os.path.dirname(os.path.abspath(__file__))


def keyed(d):
    names = sorted(n for n in os.listdir(d) if n.endswith(".mid"))
    if not names:
        return {}
    stem = min((n[:-4] for n in names), key=len)
    return {n[len(stem):-4]: os.path.join(d, n) for n in names if n.startswith(stem)}


pub, built = keyed(sys.argv[1]), keyed(sys.argv[2])
same = 0
for k in sorted(set(pub) | set(built), key=lambda k: (len(k), k)):
    if k not in pub or k not in built:
        print(f"unpaired\t{k}\t{pub.get(k, '-')}\t{built.get(k, '-')}")
        continue
    r = subprocess.run([sys.executable, "-I", os.path.join(here, "midi-notes.py"), pub[k], built[k]],
                       capture_output=True, text=True)
    first = r.stdout.splitlines()
    if r.returncode == 0:
        same += 1
    print(f"{'same' if r.returncode == 0 else 'DIFFERS'}\t{os.path.basename(pub[k])}\t{os.path.basename(built[k])}\t"
          + " | ".join(first[:4]))
print(f"total\t{same} of {len(set(pub) & set(built))} pairs with the same notes, {len(pub)} published, {len(built)} built")
