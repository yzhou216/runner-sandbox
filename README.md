<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# mutopia-prefetch: video of Chromium prefetching the Mutopia sandbox site on hover, with the Network panel of DevTools

The Mutopia website of the build-system pull request
(<https://github.com/MutopiaProject/MutopiaProject/pull/1172>) holds
speculation rules that prefetch a page of the site when the pointer rests on
a link to it.  This session records Chromium on
<https://runner-sandbox.github.io/MutopiaProject/>, deployed from
`collection-pages` at ba911bca7, with DevTools docked at the right on the
Network panel, while the X pointer rests on four links for 3 seconds each and
clicks them.

- `mutopia-prefetch/record.sh` starts the recorder and Chromium under Xvfb at
  1920x1080, with a profile whose DevTools preferences dock DevTools at the
  right, open the Network panel, and keep the log across navigations.
- `mutopia-prefetch/drive.py` finds each link through the remote debugging
  port, moves the X pointer to it with xdotool, so that Chromium sees a real
  hover, and logs the `deliveryType` of each page that opens.  It also opens
  the Network panel through the command menu of DevTools.

## Results

Run 49997365529 on `ubuntu-24.04`, Chromium 158.0.8127.0, gives
`out/prefetch.mp4` (50 s) and screenshots in the artifact `prefetch-video`.

| Link | Page | `deliveryType` |
| --- | --- | --- |
| Composers | `composer/` | `navigational-prefetch` |
| J. S. Bach | `composer/BachJS/` | `navigational-prefetch` |
| Invention No. 5 | `piece/BachJS/BWV776/bach-invention-05/` | `navigational-prefetch` |
| Collections | `collection/` | `navigational-prefetch` |

On each hover the Network panel adds a row of type `prefetch` whose
initiator is the current page.  After the click, the document has the size
`(prefetch cache)`, and the stylesheet and script come from the memory
cache.  The preview of the piece is fetched after the click, since a
prefetch fetches only the HTML.

Run 49997365529 rests the pointer beside the text.  Run 49996988723 rested it
on a link of the home page, which Chromium prefetched as well.

## Runner notes

- The Chromium of `ubuntu-24.04` exits with "No usable sandbox!" since
  AppArmor restricts unprivileged user namespaces (run 49996527184).
  `sudo sysctl --write kernel.apparmor_restrict_unprivileged_userns=0`
  before starting it lets its sandbox work, without `--no-sandbox` and the
  warning bar that comes with it.
- Recent Chromium calls the "Preserve log" checkbox "Keep log"; the DevTools
  preference `network-log.preserve-log` still sets it.
