<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft: libuv issue

Not filed.  For https://github.com/libuv/libuv/issues, best after the FreeBSD
report (freebsd-kqueue-fionbio.md) has a number to link.

## Title

freebsd: uv_poll_init() fails with UV_ENOTTY on kqueue fds on FreeBSD 15.1

## Body

On FreeBSD 15.1, `poll_nested_kqueue` fails:

```
not ok 217 - poll_nested_kqueue
# exit code 6
# Output from process `poll_nested_kqueue`:
# Assertion failed in test/test-poll.c on line 719: `uv_poll_init(uv_default_loop(), &poll_handle, fd)` okay (error: -25)
```

This is libuv 1.53.0, built and tested by Nixpkgs in a FreeBSD 15.1-RELEASE
virtual machine.  The same build passes the test on 15.0-RELEASE.

`uv_poll_init()` calls `ioctl(FIONBIO)` and, on ENOTTY, falls back to
`fcntl(F_GETFL)` and `fcntl(F_SETFL)`.  FreeBSD's `kqueue_ioctl()` rejects
FIONBIO, and `fcntl(F_SETFL)` passes O_NONBLOCK down to it as FIONBIO, so
both calls fail with ENOTTY on every release.  Up to 15.0 the kernel set
O_NONBLOCK even though the ioctl failed, so the `F_GETFL` check in
`uv__nonblock_fcntl()` found it set and returned 0.  15.1 sets the flag only
when the ioctl succeeds (FreeBSD 45fa340b10cd), so the fallback now fails.

The fix belongs in the FreeBSD kernel, where kqueue_ioctl() should accept
FIONBIO as eventfd and pipe descriptors do: FREEBSD_BUG_URL.  Until a release
has it, nested kqueue polling does not work on 15.1.

A standalone program that follows `uv__nonblock_ioctl()` and
`uv__nonblock_fcntl()` shows the difference between the two releases:
https://github.com/yzhou216/runner-sandbox/actions/runs/47811884817

The FreeBSD CI job only builds libuv, so the test suite does not run there.

Analysis done by an LLM.
