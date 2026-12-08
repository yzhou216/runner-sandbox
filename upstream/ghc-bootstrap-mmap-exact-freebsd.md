<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft: ghc-bootstrap pull request

Not filed.  For https://github.com/andreabedini/ghc-bootstrap, as a pull
request with the patch of yzhou216/nixpkgs branch
`ghc-bootstrap-503150-freebsd-fixes`
(`pkgs/development/compilers/ghc/bootstrap/6.2.2/rts-mmap-exact-freebsd.patch`),
either as a new runtime patch after `ghc622/rts/patches/0003-mblock-map-window.patch`
or folded into it.  It only matters with a FreeBSD port of the chain, which
also needs an x86_64 FreeBSD entry in configure's platform table
(`configure-x86_64-freebsd.patch` on the same branch), so it would go with
that.

## Title

Map the heap at HEAP_BASE on FreeBSD

## Body

`0003-mblock-map-window.patch` has the runtime ask `mmap` for its heap at
`HEAP_BASE` (0x500000000) and refuse megablocks outside the 64 GB from there.
GNU/Linux keeps a free address hint, but FreeBSD moves a hint that falls
where the C heap may grow, up to `kern.maxdsiz` (32 GB by default) above the
data segment, to the end of that area, and with ASLR, on in FreeBSD 15.0's
default settings, to a random page above it.  The first megablock then
comes back misaligned, `getMBlocks` falls back to an unhinted mapping, which
lands anywhere, and the runtime stops:

```
getMBlocks: 1 megablock(s) at 0x... lie outside the mblock map window at 0x500000000
```

A program that allocates megablocks as the runtime does, run 40 times on
FreeBSD 15.0, got misaligned blocks from the hint every time, with the hint
coming back as a page from 0x820eff000 to 0x82350b000, and 200 or 201 of
its 201 megablocks outside the window.

On FreeBSD, the patch asks for the address itself with `MAP_FIXED |
MAP_EXCL`, which fails rather than replace a mapping already there, and in
that case asks for any address, as `my_mmap` already does on Darwin, so the
runtime stops as before.  The same program with this change got all of its
megablocks at 0x500000000 onwards in 40 runs out of 40.  FreeBSD puts the
stack and shared libraries just above the C heap's area, 32 GB, which leaves
the heap 12 GB from `HEAP_BASE`.
