# Review of MutopiaProject#1218 (catalog-keys) at 0ae001df7, commit by commit, LilyPond 2.26.0

Session branch `mutopia/2026-12-25-review-1218m`: a fresh review of
<https://github.com/MutopiaProject/MutopiaProject/pull/1218> at 0ae001df7
on master 6cf8b654c.  `check.awk` is the awk program of the check of
`build-aux/engrave-piece.sh` at 0ae001df7 (MutopiaProject, its license),
and `check-all.awk` the same program printing every key that it reads.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51724752389>
  (`mutopia-review-1218m.yml`, success), ubuntu-latest and macos-latest:
  - `engrave`: MozartWA/KV299/Mozart-Concerto, ElgarE/there-is-sweet-music,
    WadeJF/adeste, and ChopinFF/O18/chopin-waltz-op18 with the build of
    6cf8b654c, 451e1e811, 77f2aaa16, 5bf3fafcc, and 0ae001df7.  Every
    piece has status ok at every commit, and `make check-pieces` passes.
  - `compare` (`compare.sh`): every PDF, MIDI file, and preview is byte
    for byte the same at all five commits.  Only 77f2aaa16 changes a
    published file: `Elgar-A2.ly` in `there-is-sweet-music-lys.zip`, and
    the size of the source in the metadata (18708 to 18520).  The logs
    differ only in temporary paths; Mozart-Concerto has the same 44
    warnings at every commit.  The three Mozart files that 451e1e811
    changes are not engraved: no score of the piece includes them.
  - `scratch` (`scratch.sh`) at 0ae001df7: f1 to f8 fail with the message
    and no call of LilyPond; p1 to p10 pass; a1 and a2 fail after
    LilyPond runs; r1 fails on the rule of the published source; r2
    passes, `extra.ily` gains `composer = "J. S. Bach"` and `r2.ly` keeps
    `#"BachJS"`; a catalog that Guile cannot read stops the script with
    exit status 1 and no metadata; the stamp of `#"NewKeyX"` changes when
    the catalog gains the key, that of `mutopiacomposer %{ c %} =
    #"NewKeyY"` does not.  At 6cf8b654c, f1 (sets composer) passes and f2
    fails after LilyPond runs.
  - `awk`: `/usr/bin/awk` of macos-latest (macOS 26.7.3, awk version
    20200816) gives the output of gawk 5.4.1 on the 31 case files of
    `mkcases.sh`, together and one by one.  Locally, gawk, `gawk --posix`,
    mawk 1.3.4-20240819, BusyBox 1.37.0 awk, and nawk 20261106 agree too.
