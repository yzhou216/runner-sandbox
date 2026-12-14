<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# wai-app-static: the warp executable fails without -threaded and works with it

[wai-warp-threaded.yml](.github/workflows/wai-warp-threaded.yml) builds
wai-app-static with the Haskell packages of nixpkgs-unstable (warp 3.4.15,
time-manager 0.3.2) from two sources, then serves a few files with
`warp --docroot site --port 8000 --host 127.0.0.1` on `ubuntu-latest`:

- yesodweb/wai master, b07048cdc5cedacd38f29bd7315e0ac8b094b536, whose
  `Executable warp` has no `ghc-options`;
- yzhou216/wai, branch `wai-app-static-threaded` at
  0699e852fd5ac91f08bd949af34169d86ff7eede, which adds
  `ghc-options: -threaded` (<https://github.com/yesodweb/wai/pull/1186>).

Run 49270166467:

- master: the first request fails with `curl: (56) Recv failure: Connection
  reset by peer`, and `warp` logs "GHC.Internal.Event.Thread.getSystemTimerManager:
  the TimerManager requires linking against the threaded runtime".
- `-threaded`: `/`, `/dir/`, and `/style.css` return 200, a missing path
  returns 404, and three requests are answered on one connection.

Runs 49269137735 and 49269759103 failed on mistakes in the workflow: a
response body in the checked output, and a wrong commit hash for master.
