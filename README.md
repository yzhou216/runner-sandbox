<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake: build the bcachefs installer ISO and publish it as a release

`.github/workflows/flake-bcachefs-iso.yml` builds `bcachefs-iso` of
[yzhou216/flake@fea3b20](https://github.com/yzhou216/flake/commit/fea3b2054663e69bac460beff50f958ff1f70252)
(nixpkgs `813c3fa`) on `ubuntu-latest`, with `wimpysworld/nothing-but-nix`
for disk space, and attaches the ISO to a release of the sandbox.  A release
asset may be at most 2 GiB and the ISO is 3,676,569,600 bytes, so it goes up
in two parts with its checksum and the command that joins them.

## Outcome

- Run [52905068002](https://github.com/yzhou216/runner-sandbox/actions/runs/52905068002)
  succeeded in about 8 minutes, all from cache.nixos.org, and published
  [flake-bcachefs-iso-fea3b20-52905068002](https://github.com/yzhou216/runner-sandbox/releases/tag/flake-bcachefs-iso-fea3b20-52905068002).
- The ISO's SHA-256,
  `b5116637589913e78b8ce1ad34a8dfd3cfa310289a693e6dc8e964a0515c75c8`, is the
  same as that of a build of the same revision on another machine, so the
  image is reproducible.

To publish an ISO of a later revision, change `FLAKE_REV` and push.
