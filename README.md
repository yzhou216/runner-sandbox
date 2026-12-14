<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the website of a fork's Pages run, served through a Cloudflare quick tunnel

Run 49261696324 of
[mutopia-web-preview.yml](.github/workflows/mutopia-web-preview.yml) served the
Mutopia Project website from an `ubuntu-latest` runner at
<https://precipitation-shapes-manitoba-preference.trycloudflare.com/MutopiaProject/>
for 90 minutes.

The site came from run 49257479421 of yzhou216/MutopiaProject, whose Pages
workflow built the branch `pages-preview` (`collection-pages` at 05f5ec1b7,
plus one commit that lets that branch deploy) and deployed it.  GitHub
publishes it at <https://yzhou216.github.io/MutopiaProject/> but redirects
there to <https://www.yiyuzhou.io/MutopiaProject/>, because the account's own
site, yzhou216.github.io, has the custom domain www.yiyuzhou.io.  Another
server answers that domain and returns 404 for the path.

The workflow downloads the run's `github-pages` artifact with
`actions/download-artifact`, `repository: yzhou216/MutopiaProject`, and the
sandbox's own `GITHUB_TOKEN`.  It unpacks the artifact into
`site/MutopiaProject/`, since the site was built for that base path, and
serves `site/` with `python3 -m http.server` through
`cloudflared tunnel --url`, which needs no account.

## Results

- The 727 MB artifact downloaded in 7 seconds.  The tunnel answered 17
  seconds after its step started.
- The workflow uploads the URL as the artifact `preview-url`, which
  `gh run download` fetched while the run was still going.  The `::notice`
  annotation with the URL was still missing from
  `GET /repos/{owner}/{repo}/check-runs/{job}/annotations` 12 minutes after
  its step ended.
- Through the tunnel, the home page, `collection/`,
  `collection/hymnproject/`, `composer/`, `instrument/`, `latest/`,
  `search/`, `piece/AbtF/Vocalise1/`, `feed.xml`, `pagefind/pagefind.js`, and
  `ftp/AbtF/Vocalise1/Vocalise1-a4.pdf` (as `application/pdf`) returned 200.
