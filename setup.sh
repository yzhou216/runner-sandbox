#!/bin/sh
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Installs what the dotfiles use, with the package manager given:
# apt, dnf, pacman, apk, zypper or brew.  Nix runs flow.sh in a nix shell
# instead.
set -eux
case $1 in
apt)
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -q
  apt-get install -yq --no-install-recommends bash ca-certificates curl git \
    make stow vim neovim tmux emacs-nox shellcheck
  ;;
dnf)
  dnf install -yq bash curl git make stow vim-enhanced neovim tmux \
    emacs-nox ShellCheck findutils tar hunspell-en-US
  ;;
pacman)
  pacman -Syu --noconfirm --needed bash curl git make stow vim neovim tmux \
    emacs-nox shellcheck tar
  ;;
apk)
  apk add --no-cache bash curl git make stow vim neovim tmux emacs-nox \
    shellcheck
  ;;
zypper)
  zypper -n -q install bash curl git make stow vim neovim tmux emacs-nox \
    ShellCheck tar gzip
  ;;
brew)
  export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1
  brew install neovim tmux shellcheck stow emacs
  ;;
*)
  echo "unknown package manager $1"
  exit 2
  ;;
esac
