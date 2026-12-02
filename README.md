<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# nixpkgs: programs.uwsm keeps the profile guards out of the user manager, nixosTests.uwsm under KVM

The login shell that runs `uwsm start` exports `__ETC_PROFILE_DONE` and
`__NIXOS_SET_ENVIRONMENT_DONE`, and uwsm exports them into the systemd user
manager.  Login shells of user services then skip set-environment and keep
the minimal PATH of their units.  `uwsm/patches` holds two commits on
nixpkgs 1d8eed5: the first installs `/etc/xdg/uwsm/env.d/nixos`, which
adds both to `UWSM_NEVER_EXPORT_VARNAMES`; the second adds
`nixosTests.uwsm`, which starts sway through uwsm and checks the user
manager and a login shell of a user service with a minimal PATH.

Run [46836280362](https://github.com/yzhou216/runner-sandbox/actions/runs/46836280362)
on `ubuntu-latest`:

- without-fix (only the test): failed on
  `__ETC_PROFILE_DONE leaked into the user manager`, as expected.
- with-fix: passed; no guard in the user manager, and
  `bash -lc 'command -v sway'` with only coreutils on PATH found sway.

Run [46835870326](https://github.com/yzhou216/runner-sandbox/actions/runs/46835870326)
failed with the fix as well: the env file assigned
`UWSM_NEVER_EXPORT_VARNAMES` without `export`, and uwsm only sees what the
env files export.  Earlier runs failed on the test script itself.
