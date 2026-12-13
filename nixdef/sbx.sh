#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs commands under sandbox-exec with the Darwin profile of Nix
# (nixdef/sandbox-defaults.sb, from Nix 2.36.0) plus what a build needs to
# run /bin/date and a store Python, then with one extra rule at a time.
# Shows which path the sandbox checks for symlinks, which rules fix time
# zones and ICU, and whether SBPL can allow IPv4-mapped loopback.
# Usage: sbx.sh <python3 store path>
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
py=$1/bin/python3
tmp=$(mktemp -d /private/tmp/sbx.XXXXXX)
cp "$here/probe.py" "$tmp/probe.py"
cd "$tmp" || exit 1

base="(version 1)
(deny default)
$(cat "$here/sandbox-defaults.sb")
(allow process-exec (subpath \"/bin\") (subpath \"/usr/bin\") (subpath \"/nix/store\"))
(allow file-read*
       (subpath \"/System\") (subpath \"/usr/lib\") (subpath \"/bin\")
       (subpath \"/usr/bin\") (subpath \"/nix/store\")
       (subpath \"/private/var/db/dyld\")
       (literal \"/\") (literal \"/nix\") (literal \"/usr\")
       (literal \"/usr/share\") (literal \"/private\")
       (literal \"/private/var\") (literal \"/private/var/db\"))
"

# run <name> <extra rules> <command...>
run() {
  local name=$1 extra=$2
  shift 2
  local out rc
  out=$(sandbox-exec -D "_GLOBAL_TMP_DIR=$tmp" -D "_NIX_BUILD_TOP=$tmp" \
    -D _ALLOW_LOCAL_NETWORKING=1 -p "$base$extra" "$@" 2>&1)
  rc=$?
  printf '%-34s rc=%s %s\n' "$name" "$rc" "$(echo "$out" | tr '\n' ' ' | cut -c1-220)"
}

vienna() { env TZ=Europe/Vienna /bin/date -r 1242446400 +%z; }

ls -ld /usr/share/zoneinfo /etc/localtime /var/db/timezone /var/db/timezone/zoneinfo /usr/share/icu
ls -l /usr/share/icu
echo "host: TZ=Europe/Vienna $(vienna), TZ unset $(/bin/date -r 1242446400 +%z)"

tzdb='(allow file-read* (subpath "/private/var/db/timezone"))'
tzdbvar='(allow file-read* (subpath "/var/db/timezone"))'
lt='(allow file-read* (literal "/private/etc/localtime"))'
icu='(allow file-read* (subpath "/usr/share/icu"))'

echo "== symlink semantics"
run "readlink zoneinfo (base)" "" /usr/bin/readlink /usr/share/zoneinfo
run "cat zoneinfo/Vienna (base)" "" /bin/cat /usr/share/zoneinfo/Europe/Vienna
run "cat zoneinfo/Vienna +tzdb" "$tzdb" /bin/sh -c '/bin/cat /usr/share/zoneinfo/Europe/Vienna | /usr/bin/wc -c'
run "cat zoneinfo/Vienna +tzdb(/var)" "$tzdbvar" /bin/cat /usr/share/zoneinfo/Europe/Vienna
sandbox-exec -p '(version 1)(allow default)(deny file-read* (subpath "/usr/share/zoneinfo"))' /bin/sh -c '/bin/cat /usr/share/zoneinfo/Europe/Vienna | /usr/bin/wc -c; echo rc=$?' 2>&1 | sed 's/^/  deny link path: /'
sandbox-exec -p '(version 1)(allow default)(deny file-read* (subpath "/private/var/db/timezone"))' /bin/sh -c '/bin/cat /usr/share/zoneinfo/Europe/Vienna | /usr/bin/wc -c; echo rc=$?' 2>&1 | sed 's/^/  deny target path: /'

echo "== time zones with /bin/date (want +0200 for Vienna)"
run "date Vienna (base)" "" /bin/sh -c 'TZ=Europe/Vienna /bin/date -r 1242446400 +%z'
run "date Vienna +tzdb" "$tzdb" /bin/sh -c 'TZ=Europe/Vienna /bin/date -r 1242446400 +%z'
run "date Vienna +tzdb(/var)" "$tzdbvar" /bin/sh -c 'TZ=Europe/Vienna /bin/date -r 1242446400 +%z'
run "date unset (base)" "" /bin/sh -c '/bin/date -r 1242446400 +%z'
run "date unset +tzdb" "$tzdb" /bin/sh -c '/bin/date -r 1242446400 +%z'
run "date unset +tzdb +localtime" "$tzdb$lt" /bin/sh -c '/bin/date -r 1242446400 +%z'
run "cat /etc/localtime +tzdb" "$tzdb" /bin/sh -c '/bin/cat /etc/localtime | /usr/bin/wc -c'

echo "== ICU"
run "cat icu (base)" "" /bin/sh -c '/bin/cat /usr/share/icu/*.dat | /usr/bin/wc -c'
run "cat icu +icu" "$icu" /bin/sh -c '/bin/cat /usr/share/icu/*.dat | /usr/bin/wc -c'

echo "== loopback with _ALLOW_LOCAL_NETWORKING"
for m in v4 mapped v6; do run "net $m (base)" "" "$py" "$tmp/probe.py" net "$m"; done
run "net mapped +ip6 localhost" '(allow network-outbound (remote ip6 "localhost:*"))' "$py" "$tmp/probe.py" net mapped
run "net mapped +ip ::ffff:127.0.0.1" '(allow network-outbound (remote ip "::ffff:127.0.0.1:*"))' "$py" "$tmp/probe.py" net mapped
run "net mapped +ip [::ffff:127.0.0.1]" '(allow network-outbound (remote ip "[::ffff:127.0.0.1]:*"))' "$py" "$tmp/probe.py" net mapped
run "net mapped +ip 127.0.0.1" '(allow network-outbound (remote ip "127.0.0.1:*"))' "$py" "$tmp/probe.py" net mapped
run "net mapped +ip6 *" '(allow network-outbound (remote ip6 "*:*"))' "$py" "$tmp/probe.py" net mapped
run "net mapped +tcp6 localhost" '(allow network-outbound (remote tcp6 "localhost:*"))' "$py" "$tmp/probe.py" net mapped

echo "== /etc files read by system libraries"
etc='(allow file-read* (literal "/private/etc/protocols") (literal "/private/etc/services"))'
ssl='(allow file-read* (literal "/private/etc/ssl/openssl.cnf"))'
run "cat /etc/protocols (base)" "" /bin/sh -c '/bin/cat /etc/protocols | /usr/bin/wc -c'
run "cat /etc/protocols +etc" "$etc" /bin/sh -c '/bin/cat /etc/protocols | /usr/bin/wc -c'
run "cat /etc/services (base)" "" /bin/sh -c '/bin/cat /etc/services | /usr/bin/wc -c'
run "getproto/getserv (base)" "" "$py" -c 'import socket; print(socket.getprotobyname("tcp"), socket.getservbyname("http", "tcp"))'
run "cat openssl.cnf (base)" "" /bin/sh -c '/bin/cat /etc/ssl/openssl.cnf | /usr/bin/wc -c'
run "cat openssl.cnf +ssl" "$ssl" /bin/sh -c '/bin/cat /etc/ssl/openssl.cnf | /usr/bin/wc -c'
run "system curl -V (base)" "" /usr/bin/curl -V
run "system curl file:// (base)" "" /usr/bin/curl -sS -o /dev/null "file:///System/Library/CoreServices/SystemVersion.plist"
run "system curl file:// +ssl" "$ssl" /usr/bin/curl -sS -o /dev/null "file:///System/Library/CoreServices/SystemVersion.plist"
run "getproto/getserv +etc" "$etc" "$py" -c 'import socket; print(socket.getprotobyname("tcp"), socket.getservbyname("http", "tcp"))'
run "net mapped +ip6 localhost (any op)" '(allow network* (remote ip6 "localhost:*"))' "$py" "$tmp/probe.py" net mapped
run "net mapped +ip4 localhost" '(allow network* (remote ip4 "localhost:*"))' "$py" "$tmp/probe.py" net mapped
