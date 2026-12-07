# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Checks that builds run in Nix's FreeBSD jail sandbox, before the real build
# starts.  The builder is the sandbox shell, which Nix mounts at /bin/sh, so
# the script uses only Bash builtins.  It fails when the host's headers,
# libraries or ports are visible, when the build is not jailed, or when the
# network is reachable.  The nonce makes every step build it afresh rather
# than substitute it from the step before.
{ nonce }:
derivation {
  name = "freebsd-sandbox-test";
  system = "x86_64-freebsd";
  builder = "/bin/sh";
  inherit nonce;
  args = [
    "-c"
    ''
      fail() { echo "sandbox test: $*"; exit 1; }
      for p in /usr/include /usr/lib /usr/local /lib/libc.so.7 /etc/rc.conf; do
        [ -e "$p" ] && fail "$p of the host is visible"
      done
      [ -d /nix/store ] || fail "no /nix/store"
      [ "$PWD" = /build ] || fail "build directory is $PWD, not /build"
      [ "$UID" -ne 0 ] || fail "build runs as root"
      [ "$HOSTNAME" = localhost ] || fail "host name is $HOSTNAME, not localhost"
      if (exec 3<> /dev/tcp/1.1.1.1/80) 2> /dev/null; then
        fail "network is reachable"
      fi
      echo "sandbox test: uid $UID, host $HOSTNAME, PWD $PWD, /bin/sh is ''${BASH_VERSION:-not bash}"
      echo ok > "$out"
    ''
  ];
}
