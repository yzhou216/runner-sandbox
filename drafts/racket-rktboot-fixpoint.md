<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft for Racket (not posted): rktboot leads Chez Scheme to a different fixed point

Title: rktboot: Chez Scheme bootstrapped from it reaches a different fixed point than one bootstrapped from boot/pb

Body:

Chez Scheme 10.4.1 (cisco/ChezScheme v10.4.1) bootstrapped with
`racket/src/rktboot` from Racket 9.3, run by Racket BC 9.3, builds, passes
its own fixed point check (`done (unchanged after rebuild)` after two
rebuilds) and runs normally.  Its installed `petite.boot` and `scheme.boot`
are not `$fasl-file-equal?` to those of the same Chez Scheme bootstrapped
from the shipped `boot/pb` files, though two builds from `boot/pb` are
`$fasl-file-equal?` to each other (their bytes differ only because gensym
unique names are random per session).  The same holds for pb boot files
made with `make bootquick XM=pb` from each build, on x86_64 and aarch64
Linux.

The differences come from objects of the host that end up in the
compiled code and that the fixed point never recomputes from source, because
the compiler reuses the record types of the running system:

- `#!base-rtd` is named `$base-rtd`, because `record-type-name` in
  `rktboot/record.rkt` returns `'$base-rtd` for it; Chez Scheme names it
  `base-rtd` and uses `$base-rtd` only as its uid.
- Field descriptors of a parent record type are shared with its subtypes
  (`sharing2 comparison failed`), and the name of some nongenerative record
  types is a different object from their uid where Chez Scheme uses the same
  one (`profile-counter`).
- One top-level initialization body in `petite.boot` stores a sequence of
  values in a different order, which changes its code (`code comparison
  failed`).

The `$fasl-file-equal?` reports, for the record:

    petite.boot: sharing2 comparison failed ... within fasl entry 5
    scheme.boot: code comparison failed ... within fasl entry 5

Is a bootstrap through rktboot expected to reach the same fixed point as
one through `boot/pb`, and would changes to rktboot so that it does be
welcome?
