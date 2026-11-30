#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs as root on galago, booted from the disk that
# scripts/nixos_install.sh installed, and checks that it runs the
# system that was installed.  The only argument is the store path that
# the system profile on the disk pointed to after the install.

set -uo pipefail
exec </dev/null

installed=$1
failed=0

check() {
  local what=$1
  shift
  if "$@"; then
    echo "PASS: $what"
  else
    echo "FAIL: $what"
    failed=1
  fi
}

report() {
  echo "\$ $*"
  "$@" 2>&1
  echo
}

echo "== Report"
report uname -r
report hostname
report readlink -f /run/current-system /nix/var/nix/profiles/system
report findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS -t bcachefs,vfat
report swapon --show
report df -h / /nix /home /boot
report nix path-info -Sh /run/current-system
report bootctl status --no-pager
report timeout 300 systemctl is-system-running --wait
report systemctl --failed --no-pager
report systemctl is-active display-manager.service
report free -m

echo "== Checks"
check "booted the system that nixos-install installed" \
  test "$(readlink -f /run/current-system)" = "$installed"
check "host name is galago" test "$(hostname)" = galago
check "/ is bcachefs" test "$(findmnt -no FSTYPE /)" = bcachefs
check "/nix is bcachefs" test "$(findmnt -no FSTYPE /nix)" = bcachefs
check "systemd-boot is installed" bootctl is-installed --quiet

echo "== Done"
exit $failed
