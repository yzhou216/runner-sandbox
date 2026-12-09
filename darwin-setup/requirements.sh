#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs darwin_setup.sh until each of its requirement checks stops it, and
# keeps the log, the exit status, ~/.zprofile, and a screenshot of the
# dialog of each.  usage: requirements.sh <output directory>

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
out=$1
mkdir -p "$out"
tcc='/Library/Application Support/com.apple.TCC/TCC.db'
fda="select client from access
  where service = 'kTCCServiceSystemPolicyAllFiles'"
failed=

check() {
  if "$@"; then
    echo "ok: $*"
  else
    echo "FAILED: $*"
    failed=1
  fi
}

csrutil status | tee "$out/csrutil.txt"

# Runs the setup in the background, takes a screenshot once its dialog is
# up, dismisses the dialog, and waits for the setup to exit
run_case() {
  local name=$1 script=$2 pid status=0
  rm -f ~/.zprofile
  PATH=$3 bash -x "$script" galapagos </dev/null >"$out/$name.log" 2>&1 &
  pid=$!
  for _ in $(seq 30); do
    pgrep -f 'display dialog' >/dev/null && break
    sleep 1
  done
  sleep 2
  screencapture -x "$out/$name-dialog.png" || true
  pgrep -fl 'display dialog' >"$out/$name-dialog.txt" || true
  pkill -f 'display dialog' || true
  wait "$pid" || status=$?
  echo "$status" >"$out/$name.status"
  cp ~/.zprofile "$out/$name.zprofile" 2>/dev/null || true
  sleep 3
  screencapture -x "$out/$name-after.png" || true
  echo "== $name: exit $status"
  cat "$out/$name.log"
}

# Full Disk Access missing for Terminal
sudo sqlite3 "$tcc" "delete from access
  where service = 'kTCCServiceSystemPolicyAllFiles'
    and client = 'com.apple.Terminal'"
run_case fda "$here/darwin_setup.sh" "$PATH"
check test "$(cat "$out/fda.status")" = 1
check test -s "$out/fda-dialog.txt"
check grep -q 'Terminal needs Full Disk Access' "$out/fda.log"
check grep -q "^+ open 'x-apple.systempreferences:" "$out/fda.log"
check pgrep -x 'System Settings'
check grep -qx 'bash <(curl --fail --location https://gitlab.com/yiyuz/flake/-/raw/master/scripts/darwin_setup.sh) galapagos' "$out/fda.zprofile"
check sh -c "! grep -q 'sudo' '$out/fda.log'"
pkill -x 'System Settings' || true

# Full Disk Access granted to Terminal, and SIP enabled, as a stand-in
# csrutil reports
sudo sqlite3 "$tcc" "insert or replace into access (service, client,
    client_type, auth_value, auth_reason, auth_version, flags)
  values ('kTCCServiceSystemPolicyAllFiles', 'com.apple.Terminal',
    0, 2, 4, 1, 0)"
script=$here/darwin_setup.sh
if sqlite3 "$tcc" "$fda" >"$out/fda-read.txt" 2>&1; then
  echo 'The runner reads the TCC database'
else
  # The check of the setup cannot pass here, so skip it to reach SIP
  echo "The runner cannot read the TCC database: $(cat "$out/fda-read.txt")"
  script=$out/darwin_setup-without-fda.sh
  sed 's/^if ! full_disk_access; then$/if false; then/' \
    "$here/darwin_setup.sh" >"$script"
fi
cat "$out/fda-read.txt"
mkdir -p "$out/bin"
printf '#!/bin/sh\necho "System Integrity Protection status: enabled."\n' \
  >"$out/bin/csrutil"
chmod +x "$out/bin/csrutil"
run_case sip "$script" "$out/bin:$PATH"
check test "$(cat "$out/sip.status")" = 1
check test -s "$out/sip-dialog.txt"
check sh -c "! grep -q 'Terminal needs Full Disk Access' '$out/sip.log'"
check grep -q 'System Integrity Protection is enabled' "$out/sip.log"
check grep -q 'csrutil enable --without fs --without debug --without nvram' "$out/sip.log"
check sh -c "! grep -q 'sudo' '$out/sip.log'"
check sh -c "! grep -q 'System Events.* to shut down' '$out/sip.log'"

# The shut down that follows the return, compiled without running it
check osacompile -o "$out/shutdown.scpt" \
  -e 'tell application "System Events" to shut down'

[ -z "$failed" ]
