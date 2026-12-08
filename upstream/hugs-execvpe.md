<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft: Hugs pull request

Not filed.  For https://github.com/augustss/hugs98-plus-Sep2006, as a pull
request with the patch of yzhou216/nixpkgs branch `hugs-freebsd-execvpe`
(`pkgs/by-name/hu/hugs/execvpe.patch`), or as an issue.

## Title

Rename base's execvpe, which clashes with FreeBSD 14.1's declaration

## Body

On FreeBSD 14.1 and later the library build fails in every module that
includes `HsBase.h`:

```
packages/base/include/HsBase.h:154:12: error: conflicting types for 'execvpe'
  154 | extern int execvpe(char *name, char *const argv[], char **envp);
      |            ^
/nix/store/...-libc-15.0.0/include/unistd.h:513:6: note: previous declaration is here
  513 | int      execvpe(const char *, char * const *, char * const *);
      |          ^
```

FreeBSD's `unistd.h` declares `execvpe()` since 14.1, unconditionally, and
glibc's does since 2.11 when `_GNU_SOURCE` is defined.  The first module that
fails, `System/Posix/Internals`, leaves `bootlib` without `Foreign/Ptr.so`, so
nothing else builds.

The change renames base's own `execvpe()` to `__hscore_execvpe()`, the prefix
of `HsBase.h`'s other helpers, in `HsBase.h`, `cbits/execvpe.c`,
`cbits/runProcess.c` and the foreign import of `System.Process.Internals`.
Base keeps its own implementation on every platform, as before, and macOS,
whose libc has no `execvpe()`, is unaffected.  The unix package's GHC
libraries made the same change later (`__hsunix_execvpe`).

Tested with FreeBSD 15.0 and x86_64 GNU/Linux: the library build succeeds,
and `System.Posix.Process.executeFile "sh" True ["-c", "echo $X"]
(Just [("X", "ok")])` prints `ok`.
