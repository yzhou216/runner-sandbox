<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# dotfiles: LibreWolf keeps the t3code sign-in and exempts localhost from fingerprinting resistance, from librewolf.overrides.cfg alone

LibreWolf clears cookies and site data on exit, which signs t3code
(`http://localhost:3773`) out at every restart, and its fingerprinting
resistance forces a light colour scheme, UTC, and letterboxing on every
site.  The flake commit b5d6424 kept the sign-in with the enterprise policy
`Cookies.Allow`, then was dropped so that the dotfiles could do it in
`librewolf.overrides.cfg`, which can only set prefs.

## Test

`.github/workflows/dotfiles-librewolf-cookies.yml` runs LibreWolf 161.0-1
from the nixpkgs of the user's flake (7387b85) headless under geckodriver,
on `ubuntu-latest`, with `TZ=America/Los_Angeles` and a dark system theme.
`librewolf-cookies/test.py` serves a page on port 3773 whose `/login` sets a
cookie and a localStorage item, and which reports its colour scheme, time
zone and window size.  LibreWolf signs in at `http://localhost:3773` and at
`http://127.0.0.1:3773` (the control origin), leaves for `about:blank`,
quits normally, starts again on the same profile, and reports what each
origin still has.  Letterboxing is measured in chrome, as the browser
element being smaller than its stack.  The variants:

- `before`: the overrides file of dotfiles master (`before.cfg`).
- `after`: the dotfiles change (`after.cfg` and `permissions`): it sets
  `privacy.resistFingerprinting.exemptedDomains` to `localhost`, and
  `permissions.manager.defaultsUrl` to the permissions file, which gives
  `http://localhost:3773` the `persist-data-on-shutdown` permission.
- `exception`: `before.cfg`, with `persist-data-on-shutdown` added through
  `Services.perms.addFromPrincipal`, as Manage Exceptions in Settings does.
- `policy`: `before.cfg`, with the package built as
  `librewolf.override { extraPolicies.Cookies.Allow = [ "http://localhost:3773" ]; }`.

## Result

The dotfiles took the simplest form, now in `after.cfg`: no permissions
file, and the whole host rather than port 3773.  `defaultsUrl` is the
`data:` URL `data:,host%09persist-data-on-shutdown%091%09localhost%0A`,
whose `host` entry LibreWolf expands to `http://localhost` and
`https://localhost`, private windows included; the clearing on exit
matches it by host, so every port is kept.  Run
[46389939519](https://github.com/yzhou216/runner-sandbox/actions/runs/46389939519)
checked it against a second service on port 3774: `before` cleared all
three origins, and `after` kept the cookie and localStorage of
`localhost:3773` and `localhost:3774`, exempted both from resistance
except letterboxing, and cleared `127.0.0.1`.

The earlier form, a permissions file next to the overrides for
`origin persist-data-on-shutdown 1 http://localhost:3773` (`permissions`),
passed with the other ways in run [46388066825](https://github.com/yzhou216/runner-sandbox/actions/runs/46388066825),
every job passing:

| Variant | localhost dark scheme | localhost time zone | localhost letterboxed | localhost sign-in after restart |
|---|---|---|---|---|
| before | no | UTC | yes | cleared |
| after | yes | America/Los_Angeles | yes | cookie and localStorage kept |
| exception | no | UTC | yes | kept |
| policy | no | UTC | yes | kept |

`127.0.0.1` stayed resisted and was cleared in every variant.

- Since Firefox 161, the clearing on shutdown keeps a site's data only for
  the `persist-data-on-shutdown` permission (`Sanitizer.sys.mjs`,
  `maybeSanitizeSessionPrincipals`), not for `cookie`.  Default permissions
  count, so a permissions file loaded through `defaultsUrl` is enough.
- `exemptedDomains` lifts the colour scheme and time zone, but not
  letterboxing: `RFPHelper.sys.mjs` (`_noLetterBoxingFor`) exempts only
  privileged pages, pdf.js, `about:` pages, view-source and extensions.

Run [46384504619](https://github.com/yzhou216/runner-sandbox/actions/runs/46384504619)
tried the same permissions file with the `cookie` type (`permissions-origin`
and `permissions-host`, overrides in `defaults-url.cfg`); the permission
loaded but both origins were cleared, which is how the type was found.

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
- Under resistance, `outerWidth` equals `innerWidth`, so letterboxing does
  not show from the page.

Earlier runs fixed the harness: 46382762809 (wrapper script), 46383022658
(system access flag), 46383213331 and 46383672673 (overrides not loaded,
from `XDG_CONFIG_HOME`), 46384058359 (session restore), and 46386879944
(letterboxing measured from the page).  Run 46387484106 showed that a
`cookie` exception added as older Settings did is not enough either.

## kwm media keys without playerctl

The dotfiles' kwm bindings called playerctl, which no machine installs.
`kwm-mpris/mpris`, a copy of the dotfiles' `.config/kwm/mpris`, calls a
method of `org.mpris.MediaPlayer2.Player` on the first player of the
session bus with `busctl`.  `.github/workflows/dotfiles-kwm-mpris.yml`
runs `kwm-mpris/test.sh` in `dbus-run-session` against mpv with
`mpvScripts.mpris`, playing two `lavfi` sine tracks with `--ao=null`.
Run [46396496530](https://github.com/yzhou216/runner-sandbox/actions/runs/46396496530)
passed: without a player the script exits 0; PlayPause took the status
from Playing to Paused and back; Next went to the second track and
Previous back to the first.  Run 46396196577 failed only because the
test compared two copies of the title, which mpv's metadata holds.
