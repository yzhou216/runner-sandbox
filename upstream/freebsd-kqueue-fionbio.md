<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft: FreeBSD bug report

Not filed.  For https://bugs.freebsd.org/bugzilla/, component kern, with
freebsd-kqueue-fionbio.patch attached.

## Summary

kqueue descriptors no longer accept O_NONBLOCK on 15.1 (kqueue_ioctl rejects
FIONBIO)

## Description

Since 15.1, `ioctl(fd, FIONBIO, &on)` and `fcntl(fd, F_SETFL, O_NONBLOCK)`
fail with ENOTTY on a kqueue descriptor and leave O_NONBLOCK clear, so a
kqueue cannot be made non-blocking.  On 15.0 the ioctl also returned ENOTTY,
but left the flag set, so callers that check the flag afterwards worked.

The change in behaviour comes from 45fa340b10cd ("filedesc: Close race between
fcntl(F_SETFL) and ioctl(FIONBIO/FIOASYNC)", D52721, cherry-picked from
dfd7d1610aeb), which updates the flag only when the file's `fo_ioctl` succeeds.
That fix is right, but `kqueue_ioctl()` returns ENOTTY for every command,
FIONBIO included, so a kqueue can no longer be made non-blocking at all.
eventfd, inotify and pipe descriptors accept FIONBIO as a no-op, and kqueue
never looks at O_NONBLOCK (kevent(2) blocks according to its timeout), so
kqueue_ioctl() can do the same.

This breaks libuv's `uv_poll_init()` on a kqueue descriptor (nested event
loops): it tries `ioctl(FIONBIO)`, falls back to `fcntl(F_GETFL)` and
`fcntl(F_SETFL)` on ENOTTY, and now returns UV_ENOTTY.  libuv's own test
`poll_nested_kqueue` fails on 15.1 and passes on 15.0.

## How to reproduce

kqueue-nonblock.c, next to this file, sets O_NONBLOCK on fresh kqueues with
ioctl(FIONBIO), with fcntl(F_SETFL), and in the sequence of libuv's
uv_poll_init(), which calls fcntl(F_SETFL) only if fcntl(F_GETFL) shows the
flag clear after a failed ioctl:

```sh
cc -o kqueue-nonblock kqueue-nonblock.c && ./kqueue-nonblock
```

15.0-RELEASE:

```
ioctl(FIONBIO): Inappropriate ioctl for device, O_NONBLOCK set
fcntl(F_SETFL, O_NONBLOCK): Inappropriate ioctl for device, O_NONBLOCK clear
uv_poll_init sequence: ok, O_NONBLOCK set
```

15.1-RELEASE-p6:

```
ioctl(FIONBIO): Inappropriate ioctl for device, O_NONBLOCK clear
fcntl(F_SETFL, O_NONBLOCK): Inappropriate ioctl for device, O_NONBLOCK clear
uv_poll_init sequence: Inappropriate ioctl for device, O_NONBLOCK clear
```

Both come from GitHub Actions run 47811884817 of yzhou216/runner-sandbox
(branch ghc-bootstrap/2026-12-07-freebsd-sandboxed), on amd64 virtual
machines.

## Proposed fix

freebsd-kqueue-fionbio.patch, against main at d43a40f602c9, makes
`kqueue_ioctl()` return 0 for FIONBIO.  It is untested; it should go to
stable/15 as well.

Analysis done by an LLM.
