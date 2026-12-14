<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: checks.website failing on aarch64-darwin, traced to header fields that are markups, and fixed by the header-text branch

The workflow `mutopia-darwin-website-check.yml` runs `experiment.sh`
against a commit of yzhou216/MutopiaProject.  The script changed from run
to run, and each commit of this branch holds the version of one run.

## Runners

`macos-latest` (aarch64-darwin) and `ubuntu-latest` (x86_64-linux).

## Failure

At ea209cd31, the `build-system` branch, `nix build
.#checks.aarch64-darwin.website` failed for AbtF/Vocalise1 and
AlkanCV/O75/toccatina with:

    init.ly:66:2: error: Guile signaled an error for the expression beginning here
    In procedure bytevector-u8-ref: Argument 2 out of range: 489882

## Runs

- 49222048866 (fb28cf1): checks.website with the logs of the pieces.  The
  failure reproduced.
- 49225214103, 49225250065, 49226087355 (19b0df6, dcc1382, cd7a061): a
  fontconfig configuration that names the files of DejaVu rather than
  symbolic links.  The failure stayed.  The last two runs also failed on
  bugs of the script: `bash -e`, and `tee --append`, which BSD tee lacks.
- 49265958351 (3cd8ff3): engravings that vary the Ghostscript API, the
  preview, the URLs, the title, and the wrapper of LilyPond, with no
  `--header` but `title`.  All passed.
- 49266759405 (6d0391e): in `env -i`, the engraving with every `--header`
  field of `build-aux/engrave-piece.sh` failed on darwin and the one
  without passed.  Both passed on linux.
- 49267929216 (984de9a): one field at a time, only `--header=copyright`
  failed.  `LC_ALL=C.UTF-8`, `LC_ALL=en_US.UTF-8`, `LC_CTYPE=UTF-8`, and
  `%default-port-encoding` set to UTF-8 failed as well, so the locale is
  not the cause.
- 49268886609 (7a76d8c): with `--loglevel=DEBUG`, the backtrace shows
  `header-to-file` calling `display` on the copyright markup, and
  `print-program` failing in `string-table-ref` of `system/vm/elf.scm`
  while it reads the arity of a compiled procedure.  The shell of `nix
  develop` fails the same way.
- 49270047537 (972c292): `build-system` with a commit that replaces
  `output-scopes` to write markups with `markup->string`.  checks.lilypond
  and checks.website passed on both runners.
- 49271346797 (520a0da): the `header-text` branch at 2f755f065, whose
  c2f972ed8 holds the same fix.  checks.lilypond and checks.website passed
  on both runners.

## Outcome

LilyPond 2.26.0 writes each field named with `--header` with `display`.
For a markup, `display` prints the markup's procedures, and on
aarch64-darwin printing a compiled procedure fails in Guile while it reads
the procedure's debugging information.  On x86_64-linux the field comes
out as `(#<procedure line-markup (layout props args)> ...)`.

Commit c2f972ed8 of `header-text` writes markups with `markup->string` and
leaves out values that are not strings, numbers, or markups.  At 2f755f065
both checks pass on aarch64-darwin and x86_64-linux, and the two
`catalog.json` files are the same but for `seconds` and `sizes`.
