<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Darwin sandbox = true failures: c-blosc2, vlang, virtnbdbackup

Base: Nixpkgs a39616e2c1c51a6ce9c7476f98004d7c4723dc06, macos-latest (aarch64).
`misc/build.sh` builds with a dummy attribute so the package is rebuilt.
`misc/fix.patch` is the vlang fix (the last probe round replaced `misc/dbg.nix`
and `misc/debug.sh`, which are in the branch history).

- Triage, master: run 48878964801.  sandbox = false: all three ok.
  sandbox = true: c-blosc2 ok, vlang fail, virtnbdbackup fail.
- c-blosc2: not reproducible.  The review failure was a SIGSEGV of
  `gen_plugins_corpus`; 300 consecutive runs inside the sandboxed check phase
  gave 0 failures (run 48968747029), and master passes with sandbox = true.
- vlang: V's own `$pkgconfig('sqlite3')` searches /opt/homebrew/Library/Homebrew/os/mac/pkgconfig/11
  before PKG_CONFIG_PATH.  The Homebrew file exists on the runner but is
  unreadable in the sandbox, so the lookup fails ("could not be parsed"), V
  emits no sqlite3.h include, and vbug-report and vsqlite fail to compile
  (runs 49042363698 for the pkgconfig result, 49094881959 for the error).
  Fix `PKG_CONFIG_PATH_DEFAULTS = "/var/empty"` on Darwin.  Fixed run 49096061384:
  sandbox = true and false both ok for vlang.
- virtnbdbackup: libvirt's `virGlobalInit` calls `curl_global_init`, which
  resolves to Apple's /usr/lib/libcurl.4.dylib; its libressl reads
  /private/etc/ssl/openssl.cnf, is denied, and calls exit(1) while importing
  libvirt (backtrace in run 49123899575).  `import libvirt` fails the same
  way outside this package.  OPENSSL_CONF is ignored by Apple's libressl
  (run 49096061384, fixed variant still fails).  Not fixed.
