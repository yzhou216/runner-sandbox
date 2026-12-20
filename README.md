<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# mutopia-menu-current: screenshots of the main menu of the Mutopia website before and after aria-current

The pull request <https://github.com/MutopiaProject/MutopiaProject/pull/1215>
marks the link of the main menu to the section of the page with
`aria-current`, which the stylesheet sets in bold.  These screenshots show
the header of two pages before the change, at 64d72a19e
(`manual-translation`), and after it, at 691f0c56a (`menu-current`).

Each site was built locally with `make PIECES_UNDER=ftp/MozartWA/KV387 site`.
Chromium 159.0.8154.58 took the screenshots headless at 900x118, from each
page in `dist/` with its root-relative links rewritten to `file:` URLs.

- `mutopia-menu-current/before-composer.png` and `after-composer.png`:
  `/composer/`, the first page of the section, with `aria-current="page"`
  after the change
- `mutopia-menu-current/before-composer-MozartWA.png` and
  `after-composer-MozartWA.png`: `/composer/MozartWA/`, another page in the
  section, with `aria-current="true"` after the change

No workflow runs on this branch.
