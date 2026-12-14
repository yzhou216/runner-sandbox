<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the HTML manual of a5eb26738, built with nix and served through a Cloudflare quick tunnel

Run 49264580870 of
[mutopia-manual-preview.yml](.github/workflows/mutopia-manual-preview.yml),
on `ubuntu-latest`, built `packages.manual` of the flake of
MutopiaProject/MutopiaProject at a5eb26738a824825b391f87b3ee0acdf1657892c
with `nix build github:MutopiaProject/MutopiaProject/<sha>#manual` and served
`result/share/doc/mutopia/mutopia.html` at
<https://alloy-travelling-lat-gained.trycloudflare.com/mutopia.html> for 60
minutes.  `site/index.html` redirects there.

The workflow is `templates/web-preview.yml` of a draft of the skill, with the
download of a Pages artifact replaced by `cachix/install-nix-action` and the
build.  The manual is one HTML file whose links stay within the page, so it
needs no base path.

## Results

- Pushed at 10:24:29 UTC; the job started at 10:24:34.  Installing Nix took
  3 seconds and the build 9.  The step that starts the server and the tunnel
  and waits for the URL to answer took 98 seconds (10:24:49 to 10:26:27),
  against 17 in session `mutopia/2026-12-14-web-preview`.
- `preview-url` was uploaded at 10:26:31, and `scripts/preview-url.sh`
  printed the URL at 10:26:47, 138 seconds after the push.
- Through the tunnel, `/` returned the redirect and `/mutopia.html` returned
  200 as `text/html`, 26,707 bytes, titled "Mutopia Project Manual".
- All 16 links of the table of contents, and the 83 other links within the
  page, point at ids the page holds.
