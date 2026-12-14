<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# runner-sandbox: the web preview template with the GNU static-web-server and tunnel retries

[web-preview-retry.yml](.github/workflows/web-preview-retry.yml) is
`templates/web-preview.yml` of the skill pull request, serving the Mutopia
Project website of run 49257479421 of yzhou216/MutopiaProject for 3 minutes.

Run 49328791845 printed <https://halifax-zone-financing-onion.trycloudflare.com/>
through `scripts/preview-url.sh`, and `/` and `/MutopiaProject/composer/`
answered 200.  Cloudflare refused the first two quick tunnels with "quick tunnel
provisioning failed with status 429: [10000] Tunnelstore request failed",
and the third attempt got the tunnel, 26 seconds after the first.  The
template in the skill now tries five times.
