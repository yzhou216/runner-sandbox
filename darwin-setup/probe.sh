#!/bin/bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs the commands whose status the pipelines of scripts/darwin_setup.sh
# of the flake test, and checks how the Bash of macOS and the
# nix-daemon.sh of Nix behave under `set -euo pipefail`, without running
# the setup script itself.  Each check prints its command and status.
set -uo pipefail

run() { # description, command...
  local d=$1
  shift
  echo "== $d"
  echo "\$ $*"
  "$@"
  echo "status $?"
  echo
}

run "Bash that runs the script" /bin/bash --version
run "sw_vers" sw_vers
run "csrutil status" csrutil status
run "SIP test of darwin_setup.sh under pipefail" /bin/bash -c \
  "set -euo pipefail; if csrutil status | grep 'status: enabled'; then echo enabled; else echo 'not enabled'; fi"
tcc="/Library/Application Support/com.apple.TCC/TCC.db"
q="select client from access where auth_value and service = 'kTCCServiceSystemPolicyAllFiles'"
run "sqlite3 on the system TCC database" sqlite3 "$tcc" "$q"
run "Full Disk Access test of darwin_setup.sh under pipefail" /bin/bash -c \
  "set -euo pipefail; if ! sqlite3 \"\$1\" \"\$2\" | grep 'com.apple.Terminal'; then echo 'would abort for Full Disk Access'; else echo granted; fi" _ "$tcc" "$q"
run "empty \"\$@\" in a function under set -u, Bash 3.2" /bin/bash -c \
  'set -euo pipefail; f() { echo "args: $# $*"; printf "%s\n" "$@"; }; f; f a b'
run "nix-daemon.sh under set -euo pipefail, in an empty environment" \
  env -i HOME="$HOME" USER="$USER" PATH=/usr/bin:/bin:/usr/sbin:/sbin /bin/bash -c \
  'set -euo pipefail; . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh; command -v nix; nix --version; echo "NIX_SSL_CERT_FILE=$NIX_SSL_CERT_FILE"'
run "nix-daemon.sh sourced twice under set -u" \
  env -i HOME="$HOME" USER="$USER" PATH=/usr/bin:/bin /bin/bash -c \
  'set -euo pipefail; p=/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh; . "$p"; . "$p"; echo sourced twice'
run "head of nix-daemon.sh" head -n 12 /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
