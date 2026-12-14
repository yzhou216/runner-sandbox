#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Make an installation of LilyPond 2.12.3 beam as 2.13.3 does.

Usage: emulate-2.13.3.py SCMDIR AUTO_BEAM MUSIC_FUNCTIONS

SCMDIR is the scm directory of the 2.12.3 installation.  AUTO_BEAM and
MUSIC_FUNCTIONS are scm/auto-beam.scm and scm/music-functions.scm of
2.13.3.  Auto_beam_engraver is the same in both versions, and so is
default-auto-beam-check; 2.13.3 differs in default-auto-beam-settings and
in the beat groupings that make-time-signature-set gives to \\time.  This
copies AUTO_BEAM over the one of SCMDIR and replaces the definition of
make-time-signature-set in its music-functions.scm with the one of
MUSIC_FUNCTIONS.
"""

import pathlib
import re
import shutil
import sys

DEFINITION = re.compile(
    r"^\(define-public \(make-time-signature-set .*?^\(define-public \(make-mark-set",
    re.MULTILINE | re.DOTALL)


def definition(text):
    found = DEFINITION.findall(text)
    if len(found) != 1:
        sys.exit(f"make-time-signature-set found {len(found)} times")
    return found[0]


def main(scmdir, auto_beam, music_functions):
    scm = pathlib.Path(scmdir)
    shutil.copyfile(auto_beam, scm / "auto-beam.scm")
    target = scm / "music-functions.scm"
    old = target.read_text(encoding="utf-8")
    new = definition(pathlib.Path(music_functions).read_text(encoding="utf-8"))
    target.write_text(old.replace(definition(old), new), encoding="utf-8")


if __name__ == "__main__":
    main(*sys.argv[1:])
