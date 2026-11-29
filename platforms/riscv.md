<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# RISC-V runners

- RISE runners are Docker containers with a Docker daemon available inside;
  jobs run as `runner` with `sudo`.  On the `scaleway-em-rv1` board, they have
  4 `rv64imafdcsu` CPUs, without the vector extension, 15 GiB of memory, and
  76 GB of free disk.
- RISE's documentation lists `clang` and `node`, but neither is on `PATH`;
  JavaScript actions such as `actions/checkout` run regardless.
- `cachix/install-nix-action` installs Nix, but cache.nixos.org has few
  riscv64-linux builds: `nix build nixpkgs#hello --dry-run` lists 133
  derivations to build.
