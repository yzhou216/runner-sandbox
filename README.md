# nixpkgs: mariadb pkg-config GSSAPI strictDeps build on aarch64-darwin

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

Verification runs for the strictDeps sweep of nixpkgs, after the probes on
branches `nixpkgs/2026-12-04-strictdeps-probe` (round 2),
`nixpkgs/2026-12-05-strictdeps-probe-r3` and
`nixpkgs/2026-12-05-strictdeps-probe-r4`.  Each matrix entry of
`.github/workflows/nixpkgs-strictdeps-verify.yml` builds the packages of one
`strictdeps/verify/<batch>.txt` from a commit of the yzhou216/nixpkgs fork
that holds fixes, with `strictdeps/verify.nix`, and compares each with the
cached build of nixpkgs-unstable 478c8314389e.

## Runs

- 47513566422: the qt5 wrapQtAppsHook qtwayland fix (commit 8bec7e70a880),
  with strictDeps re-enabled in lomiri-ui-toolkit and lazarus, on x86_64-linux
  and aarch64-linux.  lazarus-qt5 matches; lomiri-ui-toolkit,
  lomiri-clock-app and lomiri-calculator-app only lose `qttools-5.15.19-bin`,
  the Designer plugin directory of a build tool.
- Shebang audit: 44 packages whose probe matched but whose cached build has
  bash shebangs while bash is not a direct host input, built again with
  `overrideAttrs { strictDeps = true; }` (`override: "true"`) to compare the
  shebang lines that the reference comparison cannot see.
- 47557189622: 24 of the 44 have unpatched shebangs under strictDeps (fixed in
  round 4 by an agent).
- Shebang recheck of 45 round 2 fixes picked for the first pull requests, on
  commit d4b4ed0a60a9 (round 2 fixes and variants).
- 47611770553: no shebang differences in any built package; 13 expected
  diffs, 5 unbuilt (one batch hit its time limit).
- structuredAttrs check: the 66 packages of the 21 open pull requests, built
  with `__structuredAttrs = true` on top of their strictDeps fixes
  (commit 3256ee39ac82, `structured: "true"`), on three systems; macOS uses
  `sandbox = relaxed`.
- 47694558783: no new differences from structuredAttrs (the remaining ones
  are accepted strictDeps leaks; unbuilt or failed only where a batch hit its
  time limit, all matching on the other systems).
- Config scripts of libraries patched with `patchShebangs --build` instead of
  bash in buildInputs (review on NixOS/nixpkgs#598341), commit 5ebb46461ebf.
- Session `nixpkgs/2026-12-11-mx1`, all on `macos-latest` (aarch64-darwin,
  `sandbox = relaxed`).  `strictdeps/check-logs.nix` replaces the check phase
  with `make -k check` and prints the testsuite.log of every failed suite.
- 48791066220: mariadb-embedded and mariadb.client from c7784fa97c9c (cctools
  in nativeBuildInputs on Darwin) build; `libmariadbd.a` is merged with
  cctools libtool.  Both lose the GSSAPI plugins against the cached Darwin
  build.  mailutils from r31 89793d7a1ab7: all 46 libmu_scm tests fail,
  because dyld cannot load the uninstalled libmu_scm (libmu_dotmail missing).
- 48794924424: mailutils base 478c8314389e and r31 with all logs, and r31 with
  DYLD_LIBRARY_PATH set in preCheck (libmu_scm passes, check 3 times slower).
  mail (18), comsat (1) and imap4d (1) tests fail on this runner in base too:
  the sandbox denies reading /etc/mail.rc, bind and getcwd.
- 48804309641: r31 with libmu_dotmail and libmu_mailer added to the
  libraries that mailutils.scm loads first: all 46 libmu_scm tests pass.
- Session `nixpkgs/2026-12-11-mx2`, on `macos-latest` (aarch64-darwin,
  `sandbox = relaxed`).
- 48812347220: mariadb-embedded and mariadb.client from 6dc6e95bafb5 (libkrb5
  in buildInputs and KRB5_CONFIG on all platforms) build and match the cached
  Darwin build of 478c8314389e (same references and files): auth_gssapi.so and
  auth_gssapi_client.so are back and link krb5-1.22.3-lib; `libmariadbd.a` is
  still merged with cctools libtool.
- Session `nixpkgs/2026-12-11-mx3`, on `macos-latest` (aarch64-darwin,
  `sandbox = relaxed`).
- 48878339751: mariadb-embedded and mariadb.client from 455e1ff9c9b6
  (7a185fe761a6 with GSSAPI_LIBS and GSSAPI_FLAVOR from pkg-config, plus
  libkrb5 and that preConfigure on all platforms) build and match the cached
  Darwin build of 478c8314389e (same references and files): auth_gssapi.so and
  auth_gssapi_client.so link krb5-1.22.3-lib; `libmariadbd.a` is merged with
  cctools libtool.
