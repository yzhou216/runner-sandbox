<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Static file servers in Python, Rust, Haskell, and Common Lisp for web previews, compared on a 727 MB site

[runner-sandbox-static-servers.yml](.github/workflows/runner-sandbox-static-servers.yml)
serves the Mutopia Project site that run 49257479421 of
yzhou216/MutopiaProject built, unpacked into `site/MutopiaProject/`, with one
server per `ubuntu-latest` job.  Each job checks a list of paths with `curl`,
then fetches 3000 of its files, chosen at random, 32 at a time.  Setup is
the time from the end of the download to the server's first answer, and
includes installing Nix where the server comes from Nixpkgs.

| Server | Language | From | Setup, runs 49265391542 and 49265940344 | 3000 files |
|---|---|---|---|---|
| `python3 -m http.server` | Python | runner image | 0.2 s, 0.2 s | 5.3 s, 5.7 s |
| [static-web-server](https://static-web-server.net/) 2.44.3 | Rust | GitHub release | 0.7 s, 1.0 s | 4.8 s, 6.1 s |
| [miniserve](https://github.com/svenstaro/miniserve) 0.35.0 | Rust | GitHub release | 0.9 s, 1.1 s | 5.0 s, 4.2 s |
| Hunchentoot, [lisp/serve.lisp](lisp/serve.lisp) | Common Lisp | Nixpkgs, `sbcl.withPackages` | 19.8 s, 19.1 s | 5.2 s, 4.4 s |
| `warp` of wai-app-static 3.2.1 | Haskell | Nixpkgs | fails | |
| the same, relinked with `-threaded` | Haskell | Nixpkgs, rebuilt | 62.5 s | 6.1 s |

Every server that started answered all 3000 requests with 200, served the
largest file (6.8 MB) in under 50 ms, and refused `../` and `%2e%2e/` in the
path.  The 3000 requests take about 5 seconds with each server; starting a
`curl` for each request takes most of that.

- Directory indexes: all serve `index.html` for a path ending in `/`.
  Hunchentoot serves it only for `/` by itself, so `lisp/serve.lisp` adds a
  dispatch method for the rest.  For a directory path without the final `/`,
  Python, static-web-server, and miniserve redirect (301, 308, and 307),
  Hunchentoot returns 404, and warp serves the `index.html` without a
  redirect, so relative links in it resolve against the parent directory.
- Content types: all agree on HTML, CSS, JavaScript, PDF, and PNG.  For
  MIDI, Python sends `audio/sp-midi`, static-web-server and miniserve
  `audio/mid`, and Hunchentoot and warp `audio/midi`.  Python alone sends
  `text/x-lilypond` for `.ly` files; the rest send
  `application/octet-stream`.
- miniserve warns when `--index index.html` is missing at the root and lists
  directories without an `index.html`, which helps for browsing build
  outputs that are not a website.
- The `warp` program of `haskellPackages.wai-app-static` in Nixpkgs is linked
  without GHC's threaded runtime, so it resets every connection and logs
  "getSystemTimerManager: the TimerManager requires linking against the
  threaded runtime".  `haskell.lib.compose.appendConfigureFlag
  "--ghc-option=-threaded"` fixes it at the cost of a rebuild.
