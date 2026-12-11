#!/bin/sh
# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Installs geoai for AI agents on macOS and Linux:
#
#     curl -sSf https://codeberg.org/yiyu/geoai/raw/branch/master/install.sh | sh
#
# It creates a Python environment in ~/.geoai, builds geoai into it with
# numpy and matplotlib, which most maps and checks need, and installs the
# geoai skill, which teaches agents such as Claude Code and Codex to use
# geoai.  Building needs Rust 1.85 or later: without it, Rust is
# installed in ~/.geoai/rust and deleted once geoai is built, and nothing else
# on the computer changes.  Run it again to update geoai and the skill.  To
# remove everything:
#
#     ~/.geoai/bin/python -m geoai skill uninstall && rm -rf ~/.geoai
#
# GEOAI_HOME changes where geoai is installed, and GEOAI_REF which branch or
# tag of the repository is installed.

set -eu

home=${GEOAI_HOME:-$HOME/.geoai}
source=${GEOAI_SOURCE:-git+https://codeberg.org/yiyu/geoai.git}
ref=${GEOAI_REF:-master}

say() { printf '\n==> %s\n' "$*"; }
fail() {
	printf '\ngeoai install: %s\n' "$*" >&2
	exit 1
}

# A compiler and Git
case $(uname -s) in
Darwin)
	if ! xcode-select -p >/dev/null 2>&1; then
		xcode-select --install >/dev/null 2>&1 || true
		fail "geoai needs Apple's Command Line Tools.  Install them in the
window that opened, then run this command again."
	fi
	;;
Linux)
	if ! command -v cc >/dev/null 2>&1 || ! command -v git >/dev/null 2>&1; then
		fail "geoai needs a C compiler and Git, for example:
sudo apt install build-essential git python3-venv"
	fi
	;;
*) fail "this script supports macOS and Linux only." ;;
esac

# Python 3.9 or later
python=$(command -v python3) ||
	fail "geoai needs Python 3.9 or later: https://www.python.org/downloads/"
"$python" -c 'import sys; sys.exit(sys.version_info < (3, 9))' ||
	fail "geoai needs Python 3.9 or later, but python3 is $("$python" -V)."

# Rust 1.85 or later, else a copy in $home/rust
rust_ok() {
	version=$(rustc --version 2>/dev/null) || return 1
	version=${version#rustc }
	minor=${version#*.}
	minor=${minor%%.*}
	[ "${version%%.*}" -gt 1 ] || [ "$minor" -ge 85 ]
}
if ! rust_ok && [ -x "$HOME/.cargo/bin/cargo" ]; then
	PATH=$HOME/.cargo/bin:$PATH
fi
rust=
if ! rust_ok; then
	rust=$home/rust
	export RUSTUP_HOME="$rust" CARGO_HOME="$rust"
	PATH=$rust/bin:$PATH
	say "Installing Rust in $rust until geoai is built"
	mkdir -p "$home"
	curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs |
		sh -s -- -y --quiet --profile minimal --no-modify-path \
			>"$home/rust.log" 2>&1 ||
		fail "could not install Rust; $home/rust.log says why."
	rm "$home/rust.log"
fi

say "Creating the Python environment $home"
"$python" -m venv "$home" ||
	fail "could not create $home.  On Linux, install python3-venv."

say "Building geoai, which takes a few minutes"
"$home/bin/python" -m pip install --quiet --upgrade pip numpy matplotlib
GIT_LFS_SKIP_SMUDGE=1 "$home/bin/python" -m pip install --quiet \
	--force-reinstall --no-deps "geoai @ $source@$ref#subdirectory=python"
if [ -n "$rust" ]; then
	rm -rf "$rust"
fi

say "Installing the geoai skill"
"$home/bin/python" -m geoai skill install

say "Done"
cat <<EOF
geoai is installed in $home.  Start a new session of Claude Code, Codex, or
another agent, and ask it for a hazard map.  To remove geoai:

    $home/bin/python -m geoai skill uninstall && rm -rf $home
EOF
