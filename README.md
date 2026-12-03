<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# dotfiles: make check, stow and plugins on fresh distributions, macOS and Nix

`flow.sh` tries a snapshot of the dotfiles (`dotfiles/`) as a new machine
would get them: the repository's own `make check`, which loads each config
in a scratch home, then `make install` (stow) and `make` (vim-plug and TPM)
in a fresh home, the plugins of Vim, Neovim and tmux installed, every
program started again, bash as a login shell, and with `EMACS=full` the
whole Emacs init, which installs its packages.  `setup.sh` installs the
programs with each distribution's package manager.  The distributions run
as containers on `ubuntu-latest`; macOS runs on `macos-26` with Homebrew,
and Nix on `ubuntu-latest` with the programs of Nixpkgs.

## Outcome

Run 47150298129, all jobs green:

| Job | bash | Vim | Neovim | tmux | Emacs | make check |
|---|---|---|---|---|---|---|
| ubuntu-24.04 | 5.2.21 | `vim` is Neovim | 0.9.5 | 3.4 | 29.3, full init | 6 pass, 5 skipped |
| debian-13 | 5.2.37 | 9.1 | 0.10.4 | 3.5a | 30.1, full init | 7 pass, 4 skipped |
| fedora | 5.3.15 | 9.2 | 0.12.6 | 3.8 | 31.1 | 7 pass, 4 skipped |
| arch | 5.3.20 | 9.2 | 0.12.7 | 3.8 | 31.1, full init | 7 pass, 4 skipped |
| alpine | 5.3.9 | 9.2 | 0.12.2 | 3.7c | 30.2 | 7 pass, 4 skipped |
| opensuse | 5.3.20 | 9.2 | 0.12.6 | 3.8 | 31.1 | 7 pass, 4 skipped |
| macos-26 | 3.2.57 | 9.1 | 0.12.6 | 3.8 | 31.1, full init | 7 pass, 4 skipped |
| nix | 5.3.20 | 9.2 | 0.12.6 | 3.8 | 31.1 | 10 pass, 1 skipped |

The earlier runs found what the dotfiles fixed on the way:

- 47091066090: Neovim 0.9 and 0.10 stopped at `init.lua`, the vim of
  openSUSE without vim-data and Neovim 0.10 failed at `packadd!` of absent
  packages, and BusyBox tar lacked `--null` for `make check`.
- 47092075053: `/bin/bash` 3.2 of macOS has no `shopt -s autocd`.
- 47098924597: Emacs 29 of Ubuntu lacked `global-visual-wrap-prefix-mode`,
  built-in which-key and EditorConfig, and the `:vc` keyword of use-package;
  buffer-env asked about the `.envrc` of the cflat-ts-mode checkout during
  its install, which hung a batch Emacs (47145702746 found the same on
  Emacs 29 for buffers without a file name).

## Notes for later sessions

- Ubuntu points `vim` at Neovim once both are installed, and an Ubuntu
  container may lack `vim.basic`.  Vim before 9.1.0327 does not read
  `~/.config/vim`.
- openSUSE containers lack `/run/tmux`, where its tmux keeps sockets; set
  `TMUX_TMPDIR`.  ShellCheck there prints `get_mempolicy: Operation not
  permitted` unless docker runs with `--security-opt seccomp=unconfined`.
- macOS has no `timeout`.
- A batch Emacs that reaches a yes-or-no question waits on it, even with
  stdin from `/dev/null` inside a container, until killed.
- The pdf-tools server builds asynchronously and fails without a compiler
  and poppler, which kills a batch Emacs whenever it finishes first (Nix
  job, 47093366398); in a Fedora container without a locale, enchant finds
  no dictionary and Emacs dies of SIGPIPE.
