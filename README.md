<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# scrollreversed: fixed lines per wheel step, from unit tests to Chrome on macOS

Tested an unpushed series that adds DiscreteScroll's fixed lines per wheel
step to [scrollreversed](https://github.com/yzhou216/scrollreversed).
`scrollreversed/` holds the tree of its last commit, and
`scrollreversed.bundle` its history from master.

- `probe/fields.m` (run 46312912776, macos-latest, macOS 26.7.2 arm64) prints
  how CoreGraphics fills and couples the line, fixed-point, and point deltas
  of scroll events, and what AppKit reads from them.
- `test` (macos-latest) runs `cargo test`, Clippy with warnings denied, and
  `cargo fmt --check` on stable and nightly for every commit of the series,
  checks that the snapshot matches the last commit, and renders the manual
  pages.
- `e2e` (macos-latest) installs the release binary as a launchd agent with
  Accessibility granted through `TCC.db`.  `probe/observe.swift` posts
  wheel-like and trackpad-like events at the HID level and reads them after
  every session tap, compared with `probe/expected/`, for four
  configurations.  `probe/app.swift` and `probe/page.html` record what
  AppKit, a WKWebView, and Google Chrome receive.
- `nix` (ubuntu-latest) runs `nix build` (the cross build, with the tests
  that run on GNU/Linux) and `nix flake check`.

Outcome: everything passed in run 46315290544.  Run 46313946068 passed the
tests of the feature commit alone, and run 46314539514 passed everything
but Chrome's second launch (see below).

## Findings

- CoreGraphics creates an event of N lines with a line delta of N, a
  fixed-point delta of N, and a point delta of 10 N, the 10 pixels per line
  of `CGEventSourceGetPixelsPerLine`.  Writing the line delta alone, as
  DiscreteScroll does, recomputes the fixed-point delta to N but the point
  delta to 8 N.  Writing the other two deltas changes nothing else.
- `NSEvent.deltaY`, and `scrollingDeltaY` without precise deltas, is the
  fixed-point delta; WebKit and Chrome scroll 40 pixels per unit of it.
- Events that CoreGraphics creates carry no HID event, so the embedded HID
  delta is only tested with one that `IOHIDEventCreateScrollEvent` creates.

Received with the mouse reversed (DOM deltas in pixels; Chrome scrolled by
about these amounts, and WKWebView too after its first event):

| Step                           | AppKit deltaY, no lines | 3 lines | WebKit and Chrome, no lines | 3 lines |
| ------------------------------ | ----------------------- | ------- | --------------------------- | ------- |
| 1 line                         | -1                      | -3      | 40                          | 120     |
| 1 line, fixed 0.1 (slow notch) | -0.1                    | -3      | 4                           | 120     |
| 5 lines, fixed 4.6 (fast spin) | -4.6                    | -3      | 184                         | 120     |
| 30 pixels, continuous          | -3 (30 px)              | same    | 30                          | 30      |

WKWebView in `app.swift` ignored the first wheel event for scrolling and
applied the others late, so its scroll offsets are read 1.5 s later.

## Runner quirks

- A page served by `python3 -m http.server` on 127.0.0.1 raised the Local
  Network prompt for Python on Chrome's second launch, and the page never
  loaded.  A `file://` page that logs through `console.log`, with Chrome's
  `--enable-logging=stderr --v=1`, needs no network.
