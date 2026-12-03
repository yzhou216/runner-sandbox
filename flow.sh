#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Tries the dotfiles of dotfiles/ as a new machine would get them: first
# their own make check, then make install (stow) and make (vim-plug and
# TPM) in a fresh home, with the plugins installed and every program started
# again.  With EMACS=full, Emacs also loads its init, which installs its
# packages.  Results go to out/results.txt as "PASS|FAIL|INFO NAME DETAIL".
set -uo pipefail
here=$(pwd)
out=$here/out
mkdir -p "$out"

record() {
  echo "$*" | tee -a "$out/results.txt"
}

# step NAME COMMAND...: runs COMMAND with its output in out/NAME.log, and
# records whether it succeeded
step() {
  local name=$1 status
  shift
  "$@" >"$out/$name.log" 2>&1
  status=$?
  if ((status == 0)); then
    record "PASS $name"
  else
    record "FAIL $name status $status: $(tail -n 3 "$out/$name.log" | tr '\n' ' ')"
  fi
}

{
  uname -a
  cat /etc/os-release 2>/dev/null || sw_vers
  for program in bash vim nvim tmux emacs git stow make shellcheck ls tar; do
    printf '%s: ' "$program"
    case $program in
    tmux) tmux -V ;;
    ls | tar) (command -v "$program" && "$program" --version 2>&1 | head -n 1) | tr '\n' ' '; echo ;;
    *) "$program" --version 2>&1 | head -n 1 ;;
    esac
  done
} >"$out/versions.txt" 2>&1
cat "$out/versions.txt"

# The snapshot as a Git checkout, which tests/check lists files from
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
cp -R dotfiles "$home/dotfiles"
cd "$home/dotfiles" || exit 1
git init -q && git add -A &&
  git -c user.name=sandbox -c user.email=sandbox@invalid commit -qm snapshot

# 1. make check, with nothing installed in the home
tests/check >"$out/check.log" 2>&1
status=$?
cat "$out/check.log"
if ((status == 0)); then
  record "PASS make-check $(grep -c '^pass' "$out/check.log") passed, $(grep -c '^skip' "$out/check.log") skipped"
else
  record "FAIL make-check $(grep '^FAIL' "$out/check.log" | tr '\n' ' ')"
fi

# 2. The dotfiles linked into the fresh home, and the plugin managers
export HOME=$home
# Containers of openSUSE lack /run/tmux, where its tmux keeps sockets
export TMUX_TMPDIR=$home
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
step make-install make install
step make-default make
find "$HOME" -maxdepth 2 -type l | sort >"$out/links.txt"

# 3. Each program with the plugins installed, then started again
# Ubuntu points vim at Neovim once both are installed, and may lack vim.basic
vim=vim
command -v vim.basic >/dev/null && vim=vim.basic
if "$vim" --version | grep -q '^NVIM'; then
  record "INFO vim is Neovim, so the Vim steps are left out"
else
  vim_flags=(-u "$HOME/.config/vim/vimrc" -N -i NONE -es)
  # Vim reads ~/.config/vim, where make puts vim-plug, from 9.1.0327 on
  if "$vim" -N -u NONE -i NONE -es '+if has("patch-9.1.0327") | qa! | endif' '+cq'; then
    step vim-plug-install "$vim" "${vim_flags[@]}" --cmd "redir! > $out/vim-plug-messages.log" \
      '+PlugInstall --sync' '+qa!'
    ls "$HOME/.local/share/vim/plugged" >"$out/vim-plugged.txt" 2>&1
  else
    record "INFO vim predates 9.1.0327, which reads ~/.config/vim, so its plugins are left out"
  fi
  step vim-start "$vim" "${vim_flags[@]}" --cmd "redir! > $out/vim-messages.log" '+qa!'
fi
nvim_errmsg() {
  nvim --headless -i NONE \
    '+lua vim.fn.writefile(vim.split(vim.v.errmsg, "\n"), vim.env.HOME .. "/errmsg")' \
    '+qa!' >"$out/nvim-output.log" 2>&1
  [ -f "$HOME/errmsg" ] && ! grep -v '^$' "$HOME/errmsg"
}
step nvim-first nvim_errmsg
step nvim-start nvim_errmsg
tmux_load() {
  tmux -L sandbox -f /dev/null new-session -d \; source-file "$HOME/.config/tmux/tmux.conf"
  local status=$?
  sleep 3
  tmux -L sandbox show-messages
  tmux -L sandbox show-messages | grep 'returned [0-9]' && status=1
  tmux -L sandbox kill-server
  return $status
}
step tpm-install "$HOME/.local/share/tmux/plugins/tpm/bin/install_plugins"
step tmux-start tmux_load
bash_login() {
  bash -l -c 'alias; type vim; echo "PATH=$PATH"' </dev/null
}
step bash-login bash_login
# The system's own bash, which is 3.2 on macOS
if [ -x /bin/bash ]; then
  /bin/bash --version | head -n 1 >>"$out/versions.txt"
  bash_system() {
    /bin/bash -l -c 'alias; echo "PATH=$PATH"' </dev/null
  }
  step bash-system bash_system
fi
if [[ ${EMACS:-} == full ]]; then
  # use-package reports an error in a :config or :init as a warning and goes
  # on, so such lines fail the step too
  emacs_init() {
    local status
    # macOS has no timeout
    $(command -v timeout >/dev/null && echo timeout 900) emacs --batch \
      -l "$HOME/.config/emacs/early-init.el" -l "$HOME/.config/emacs/init.el" \
      >"$out/emacs-output.log" 2>&1 </dev/null
    status=$?
    cat "$out/emacs-output.log"
    ! grep -E '^(Error|Warning) \(use-package\)|^Debugger entered' "$out/emacs-output.log" && return "$status"
    return 1
  }
  step emacs-init emacs_init
fi
record "INFO done in $SECONDS s"
cd "$here" && ! grep -q '^FAIL' "$out/results.txt"
