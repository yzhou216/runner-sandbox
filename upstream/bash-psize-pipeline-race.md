<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft, not sent: bash 5.3 builtins/psize.sh reads its result before the probe has written it

Target: bug-bash, <bug-bash@gnu.org>.

## Summary

`builtins/psize.sh` of bash 5.3 runs

    ./psize.aux 2>"$TMPFILE" | sleep 3

and tests `[ -s "$TMPFILE" ]` right after the pipeline.  `psize.aux` writes the
pipe capacity to standard error from its SIGPIPE handler, which runs when
`sleep` exits.  The test is only correct when the shell that runs `psize.sh`
waits for `psize.aux` as well as for `sleep`.  A shell that returns from the
pipeline as soon as its last command exits can run the test before the handler
has written.  The file is then empty, and the script prints the fallback
`#define PIPESIZE 512` instead of the capacity of the pipe.  `redir.c` takes
`HEREDOC_PIPESIZE` from this value, and `ulimit -p` reports it.

## Observed

The shell was bash 2.05b, used as the build shell when bootstrapping bash 5.3
from source in Nixpkgs (minimal-bootstrap).  On GitHub-hosted x86_64 runners
with Linux 6.x, with `psize.aux` compiled by tcc and musl:

- Running `bash ./psize.sh` 40 times printed 512 in 34 runs on one runner and
  in none on another.
- A copy of `psize.c` that records its progress on another file descriptor
  showed, in the same runs, that the file was empty when tested right after
  the pipeline and held 65536 about one second later.  The program had started
  and had installed its handler in every run.

The result of the build therefore depends on the speed and scheduling of the
machine.  Two builds of the same bash 5.3 differed in one comparison immediate
in `here_document_to_fd`, `cmp $0x10000,%rax` against `cmp $0x200,%rax`.

## Not observed

Shells that wait for every command of a pipeline, which includes current bash,
do not show the race.

## Possible fix

Wait for `psize.aux` explicitly, for example by running it in the background
and calling `wait` on it after `sleep` returns, or by testing the file only
after `psize.aux` has exited.
