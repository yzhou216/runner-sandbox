<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nix Darwin sandbox defaults: time zones, ICU, /etc/protocols and IPv4-mapped loopback on aarch64-darwin

Nixpkgs `a39616e2c1c51a6ce9c7476f98004d7c4723dc06`, `macos-latest` runners,
Nix 2.36.0 from `cachix/install-nix-action`, `sandbox = true`, host time zone
set to Asia/Tokyo.  Files are in `nixdef/`; `nixdef/sandbox-defaults.sb` is
taken from Nix 2.36.0 (LGPL-2.1) for the `sandbox-exec` checks.

- Default Nix (run 49125067591, job `default`): `/usr/share/zoneinfo`,
  `/private/var/db/timezone`, `/usr/share/icu`, `/etc/protocols`,
  `/etc/services` and `/etc/ssl/openssl.cnf` all give EPERM;
  `TZ=Europe/Vienna` gives offset 0; `dumpcap -D` segfaults;
  `getprotobyname` fails.  `python3Packages.django` fails 8 time zone tests,
  `python3Packages.pyshark` fails 4.  tzlocal, time-machine, python-dateutil
  and pendulum pass.
- `sandbox-exec` (`nixdef/sbx.sh`, runs 49125067591 and 49128280015): denying
  either the symlink `/usr/share/zoneinfo` or its target
  `/private/var/db/timezone` blocks reading a zone file, so the sandbox
  checks both.  Profile paths are not canonicalized: a rule for
  `/var/db/timezone` does not match.  `/etc/localtime` stays unreadable
  unless `/private/etc/localtime` itself is allowed.  SBPL rejects any host
  other than `*` or `localhost` ("host must be * or localhost"); `localhost`
  with `ip`, `ip4`, `ip6` or `tcp6` does not match `::ffff:127.0.0.1`; only
  `(remote ip6 "*:*")` lets the IPv4-mapped connect through.  Apple's
  `/usr/bin/curl` exits with "Auto configuration failed" unless
  `/private/etc/ssl/openssl.cnf` is readable.
- `extra-sandbox-paths = /private/var/db/timezone /usr/share/icu` (run
  49125067591, job `paths`): time zones and `dumpcap -D` work, django and
  pyshark pass, `/etc/localtime` stays hidden (TZ unset gives 0).
- `allowed-impure-host-deps` extended (run 49128280015):
  `__impureHostDeps = [ "/private/var/db/timezone" "/usr/share/icu" ]`
  works, `[ "/var/db/timezone" ]` is accepted but has no effect.
  `extra-allowed-impure-host-deps` is an unknown setting in 2.36.0 (set of
  paths not appendable; fixed on Nix master by a098d2f6).
- Patched daemon, `nixVersions.nixComponents_2_36.appendPatches`, built in
  about 8 minutes:
  - `nixdef/0001-*.patch` only (run 49125067591, job `patched`): same as
    `paths`; django (18177 tests OK) and pyshark (70 passed) pass.
  - Both patches (run 49129244954): probe also reads `/etc/protocols` and
    `/etc/services`, `getprotobyname`/`getservbyname` work; django, pyshark,
    tzlocal, time-machine, python-dateutil, pendulum and matcha-rss-digest
    pass.  lazysql gets past the `/etc/protocols` panic and then fails on
    `listen tcp6 [::1]:0` (needs `__darwinAllowLocalNetworking`).  Default
    Nix in the same run: lazysql and matcha-rss-digest panic on
    `open /etc/protocols: operation not permitted`.
- IPv4-mapped loopback: Python AF_INET6 connect to `::ffff:127.0.0.1` and
  the JDK's default dual stack connect to `127.0.0.1` get EPERM with
  `__darwinAllowLocalNetworking` in every mode;
  `-Djava.net.preferIPv4Stack=true` works.
