<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# dotfiles: keeping t3code's LibreWolf sign-in with only librewolf.overrides.cfg

LibreWolf clears cookies and site data on exit, which signs t3code
(`http://localhost:3773`) out at every restart.  The flake commit b5d6424
fixed this with the enterprise policy `Cookies.Allow`, then was dropped so
the dotfiles could do it in `librewolf.overrides.cfg` instead.  An overrides
file can only set prefs, so this session tried the one pref that adds
permissions: `permissions.manager.defaultsUrl`, pointing at a default
permissions file next to the overrides.

## Test

`.github/workflows/dotfiles-librewolf-cookies.yml` runs LibreWolf 161.0-1
from the nixpkgs of the user's flake (7387b85) headless under geckodriver,
on `ubuntu-latest`.  `librewolf-cookies/test.py` serves a page on port 3773
whose `/login` sets a cookie and a localStorage item.  LibreWolf signs in at
`http://localhost:3773` and at `http://127.0.0.1:3773` (the control origin),
leaves for `about:blank`, quits normally, starts again on the same profile,
and reports what each origin still has.  The variants:

- `before`: the overrides file of dotfiles master (`before.cfg`).
- `origin`: `after.cfg`, which sets `permissions.manager.defaultsUrl`, and
  `permissions-origin` (`origin cookie 1 http://localhost:3773`).
- `host`: the same with `permissions-host` (`host cookie 1 localhost`).
- `policy`: `before.cfg`, with the package built as
  `librewolf.override { extraPolicies.Cookies.Allow = [ "http://localhost:3773" ]; }`.

## Result

Run [46384504619](https://github.com/yzhou216/runner-sandbox/actions/runs/46384504619):

| Variant | `cookie` permission of localhost | localhost after restart | 127.0.0.1 after restart |
|---|---|---|---|
| before | none | cleared | cleared |
| origin | 1 for `http://localhost:3773` | cleared | cleared |
| host | 1 for `http://localhost` and `https://localhost` | cleared | cleared |
| policy | 1 for `http://localhost:3773` and `http://localhost.:3773`, expire type 3 (policy) | cookie and localStorage kept | cleared |

The default permissions file loads, and `testPermissionFromPrincipal` and
`getAllByTypes` both return its entries, but the clearing on shutdown
ignores them.  Only the policy keeps the sign-in, so the overrides file
cannot replace b5d6424.

## Notes

- geckodriver refuses the nixpkgs wrapper script ("binary is not a Firefox
  executable"); pass `lib/librewolf/librewolf`, which the wrapper runs.
- Chrome context needs `--allow-system-access` on geckodriver itself;
  passing `-remote-allow-system-access` to the browser is refused.
- LibreWolf reads `librewolf.overrides.cfg` from `$XDG_CONFIG_HOME`
  before `$HOME/.config`, and GitHub runners set `XDG_CONFIG_HOME`, so a
  test home must set both.
- With `browser.startup.page = 3`, session restore reloads the last page at
  the next start; a test whose last page sets data then seems to keep it.

Earlier runs on this branch fixed the harness: 46382762809 (wrapper
script), 46383022658 (system access flag), 46383213331 and 46383672673
(overrides not loaded, from `XDG_CONFIG_HOME`), and 46384058359 (session
restore).  The runs fail as a whole because the `origin` and `host` jobs
fail their expectation; `before` and `policy` pass.
