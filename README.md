<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nine Rust static file servers benchmarked with wrk on ubuntu-latest, and through a Cloudflare quick tunnel

[runner-sandbox-rust-servers.yml](.github/workflows/runner-sandbox-rust-servers.yml)
serves the Mutopia Project site that run 49257479421 of
yzhou216/MutopiaProject built (727 MB, for the base path `/MutopiaProject/`)
from `site/MutopiaProject/`, with every server in one job, one after
another, on two `ubuntu-latest` runners per run.
[bench/run.sh](bench/run.sh) checks each server once with
[bench/check.sh](bench/check.sh), then loads it with wrk over keep-alive
connections in three rounds of different order: listed, reversed, and
shuffled.  [bench/servers.sh](bench/servers.sh) holds the download and the
command line of each server, and [bench/summary.sh](bench/summary.sh) the
tables of each job.
[runner-sandbox-rust-servers-tunnel.yml](.github/workflows/runner-sandbox-rust-servers-tunnel.yml)
measures four of them through one quick tunnel with
[tunnel/run.sh](tunnel/run.sh).

- wrk 4.1.0 from Ubuntu 26.04.1 runs with 2 threads pinned to one physical
  core (CPUs 0 and 1), and the server is pinned to the other (CPUs 2 and 3).
  Each workload runs 2 s of warm-up, then 10 s measured.  Every server is
  started afresh in each round.
- Workloads: `/MutopiaProject/index.html` with 64 connections; 4000
  distinct files chosen at random with a fixed seed (256 MB in all),
  percent-encoded, with 64 connections; the largest file
  (`ftp/MozartWA/KV250/kv250/kv250-let-pdfs.zip`, 6.8 MB) with 16
  connections.
- Start-up is the time from launch to the first HTTP answer, polled every
  10 ms; peak memory is `VmHWM` of the server process.
- "Server CPU" in the job summaries is the server's CPU time over the
  measured 10 s.  static-web-server, www, pingclair, and ferron kept their
  two CPUs busy (1.6 to 2.0) and pingap stayed at 1.4 to 1.6.  miniserve,
  dufs, and simple-http-server used 0.1 to 1.1 on the small page and the
  random files but about 2 on the largest file (see Surprises).  wrk used
  0.03 to 1.09 of its two CPUs, except against nano-web, where it used 1.5
  to 2.0, so the nano-web figures are lower bounds.

## Runners

| Label | Run | Job | CPU |
|---|---|---|---|
| A | 49273726827 | runner-1 | Intel Xeon Platinum 8573C |
| B | 49273726827 | runner-2 | AMD EPYC 9V74 |
| C | 49278806555 | runner-1 | Intel Xeon Platinum 8573C |
| D | 49278806555 | runner-2 | Intel Xeon 6973P-C |

Each has 4 vCPUs (2 cores with 2 threads each) and 16 GB of memory, and runs
Ubuntu 26.04.1 with Linux 7.0.0-1020-azure.

## Versions and command lines

The latest release of each, fetched with `gh release download` in the job,
the GNU/Linux build where the release has one.  `PORT` and `ROOT` stand for
the port and `site`.

| Server | Version | Asset | Command line |
|---|---|---|---|
| [static-web-server](https://github.com/static-web-server/static-web-server) | v2.44.3 | `*-x86_64-unknown-linux-gnu.tar.gz` | `static-web-server --host 127.0.0.1 --port PORT --root ROOT` |
| [miniserve](https://github.com/svenstaro/miniserve) | v0.35.0 | `*-x86_64-unknown-linux-gnu` | `miniserve --interfaces 127.0.0.1 --port PORT --index index.html ROOT` |
| [dufs](https://github.com/sigoden/dufs) | v0.47.0 | `*-x86_64-unknown-linux-musl.tar.gz` (no GNU build) | `dufs --bind 127.0.0.1 --port PORT --render-index --log-format '' ROOT` |
| [ferron](https://github.com/ferronweb/ferron) | 2.8.1 | `*-x86_64-unknown-linux-gnu.zip` | `ferron serve --listen-ip 127.0.0.1 --port PORT --root ROOT --log off` |
| [simple-http-server](https://github.com/TheWaWaR/simple-http-server) | v0.8.0 | `x86_64-unknown-linux-musl-simple-http-server` (no GNU build) | `simple-http-server --ip 127.0.0.1 --port PORT --index --silent ROOT` |
| [nano-web](https://github.com/radiosilence/nano-web) | v1.6.0 | `nano-web-linux-amd64-gnu` | `nano-web serve ROOT --port PORT --log-level warn` (no option for the address) |
| [www](https://github.com/nbari/www) | 3.2.0 | `*-x86_64-unknown-linux-gnu.tar.gz` | `www --bind 127.0.0.1 -p PORT -q -r ROOT` (no long form of `-p`, `-q`, `-r`) |
| [pingap](https://github.com/vicanso/pingap) | v0.17.0 | `pingap-linux-gnu-x86.tar.gz` | `pingap --conf FILE`, a `directory` plugin with `chunk_size = "64kb"` |
| [pingclair](https://github.com/dorianverlaine/pingclair) | v0.2.5 | `pingclair-linux-x86_64.tar.gz` | `pingclair file-server --listen 127.0.0.1:PORT --root ROOT` |

Per-request logging is off in each: dufs, simple-http-server, ferron, and www
log every request unless told not to; the rest log requests only when asked.
Thread counts are each server's default.

- Added beyond the five asked for: nano-web (keeps the whole site in memory,
  release of 2026-12-11), www (release of 2026-12-05), pingap (a reverse
  proxy on Pingora with a `directory` plugin, release of 2026-12-04), and
  pingclair (a Pingora server with a `file-server` command, release of
  2026-12-06, started in 2026-07).
- Skipped: sfz (archived, last release 2022), binserve (last release 2022),
  see (last release 2022), http-server-rs/http-server (its latest release,
  0.8.9 of 2024, has no binaries), thecoshman/http (Windows binaries only),
  lomirus/live-server (no binaries; a development server with live reload),
  ttys3/static-server (no binaries, last release 2024), and ferron
  3.0.0-rc.11 (a pre-release; 2.8.1 is ferron's latest release).

## Correctness

The same on all four runners.  Every server served `index.html` for
`/MutopiaProject/` and `/MutopiaProject/collection/` byte for byte, answered
404 for `missing-page/` and `missing.html`, and refused all 12 paths that
leave the root (`/../canary.txt`, `%2e%2e/`, `%2E%2E/`, `..%2f`,
`%2e%2e%2f`, `..%5c`, the same below `/MutopiaProject/`, and 16 levels of
each up to `/etc/passwd`) with 400, 403, or 404 and without the file.

| Server | Without `/` | HTML, CSS, JS, XML | PDF, MIDI, PNG | Range | 4000 files |
|---|---|---|---|---|---|
| static-web-server | 308 | `text/html; charset=utf-8`, `text/css`, `text/javascript`, `text/xml; charset=utf-8` | `application/pdf`, `audio/mid`, `image/png` | 206 | all 200, sizes right |
| miniserve | 307 | `text/html; charset=utf-8`, `text/css; charset=utf-8`, `text/javascript`, `text/xml` | same | 206 | same |
| dufs | 200, no redirect | each with `charset=UTF-8` | same | 206 | same |
| ferron | 301 | `text/html`, `text/css`, `text/javascript`, `application/xml` | `application/pdf`, `audio/midi`, `image/png` | 206 | same |
| simple-http-server | 200, no redirect | `text/html`, `text/css`, `text/javascript`, `text/xml` | `application/pdf`, `audio/mid`, `image/png` | 206 | same |
| nano-web | 200, no redirect | same | same | not supported, 200 | same |
| www | 301 | same | same | 206 | same, but 301 for `.../index.html` |
| pingap | 301 | same | same | 206 | same |
| pingclair | 308 | each with `charset=utf-8` | same | 206 | same |

- Without a redirect, relative links in a directory's `index.html` resolve
  against its parent, as the earlier session found for warp.
- www answers every path that ends in `/index.html` with 301 to its
  directory: 691 of the 4000 files.  Run 49273726827 requested them as
  files, so its random-files results are left out; run 49278806555 requests
  them as directories, as the site's links do.
- `.ly`: dufs sends `text/plain`, ferron sends no content type (nor for
  `.pf_fragment` and `.pagefind`), and the rest send
  `application/octet-stream`.
- Compression on request (`Accept-Encoding: gzip, br, zstd`):
  static-web-server and ferron zstd, nano-web br, pingclair gzip, the rest
  none.

## Results

Medians of the three rounds; in parentheses, the spread of the rounds,
(largest - smallest) / median.

### One small page, 64 connections

Requests per second, p50 / p99 latency in ms.  www gets `/MutopiaProject/`,
since it redirects `index.html`.

| Server | A | B | C | D |
|---|---|---|---|---|
| nano-web | 208,820, 0.15 / 0.34 (1%) | 140,618, 0.36 / 0.97 (5%) | 210,564, 0.24 / 0.34 (1%) | 267,093, 0.22 / 0.31 (0%) |
| static-web-server | 82,446, 0.77 / 1.18 (2%) | 44,780, 1.48 / 2.17 (3%) | 82,809, 0.77 / 1.17 (2%) | 116,621, 0.56 / 0.88 (3%) |
| www | 75,609, 0.86 / 1.50 (2%) | 40,479, 1.58 / 2.95 (4%) | 75,673, 0.86 / 1.50 (1%) | 98,669, 0.65 / 1.24 (3%) |
| pingclair | 61,459, 1.04 / 1.57 (2%) | 34,441, 1.93 / 2.83 (2%) | 61,606, 1.03 / 1.55 (1%) | 82,335, 0.78 / 1.26 (2%) |
| ferron | 42,273, 1.54 / 2.14 (1%) | 28,669, 2.62 / 4.02 (11%) | 42,048, 1.72 / 2.50 (1%) | 56,175, 1.19 / 1.86 (4%) |
| pingap | 26,389, 2.44 / 3.21 (1%) | 17,501, 3.68 / 5.29 (8%) | 26,120, 2.47 / 3.27 (2%) | 30,701, 2.08 / 2.79 (6%) |
| miniserve | 1,830, 40.96 / 42.00 (22%) | 1,813, 40.96 / 42.01 (22%) | 1,882, 40.96 / 42.01 (15%) | 1,803, 40.97 / 42.00 (4%) |
| simple-http-server | 1,646, 40.99 / 42.04 (0%) | 1,632, 40.99 / 42.22 (0%) | 1,650, 40.99 / 42.05 (0%) | 1,656, 40.99 / 42.04 (1%) |
| dufs | 1,620, 41.00 / 42.97 (1%) | 1,596, 41.00 / 43.04 (0%) | 1,613, 41.00 / 42.99 (0%) | 1,637, 41.00 / 42.95 (2%) |

### 4000 files chosen at random, 64 connections

Run 49278806555 only.  Requests per second, p50 / p99 latency in ms.

| Server | C | D |
|---|---|---|
| nano-web | 60,313, 0.95 / 2.17 (11%) | 71,902, 0.82 / 1.88 (4%) |
| www | 31,933, 1.95 / 4.27 (3%) | 39,940, 1.55 / 3.28 (3%) |
| static-web-server | 24,436, 2.60 / 4.89 (0%) | 31,875, 1.98 / 3.83 (3%) |
| pingclair | 19,649, 3.14 / 6.88 (3%) | 23,812, 2.58 / 5.81 (3%) |
| pingap | 12,659, 4.32 / 25.49 (2%) | 14,047, 3.90 / 23.00 (6%) |
| ferron | 12,185, 4.99 / 19.15 (7%) | 13,714, 4.44 / 10.97 (1%) |
| miniserve | 1,945, 40.97 / 42.04 (2%) | 1,911, 40.97 / 42.02 (5%) |
| simple-http-server | 1,868, 40.99 / 42.31 (2%) | 1,981, 40.98 / 42.04 (1%) |
| dufs | 1,689, 41.00 / 43.03 (1%) | 1,705, 41.00 / 42.98 (0%) |

### The largest file, 16 connections

MB/s.

| Server | A | B | C | D |
|---|---|---|---|---|
| nano-web | 6,801 (1%) | 4,729 (2%) | 7,244 (7%) | 9,435 (5%) |
| static-web-server | 3,220 (1%) | 2,007 (2%) | 3,281 (1%) | 4,659 (2%) |
| simple-http-server | 2,870 (1%) | 2,760 (3%) | 3,245 (8%) | 4,236 (1%) |
| www | 2,794 (3%) | 2,411 (2%) | 3,186 (4%) | 4,314 (7%) |
| miniserve | 2,627 (4%) | 1,879 (2%) | 2,821 (5%) | 3,263 (7%) |
| ferron | 2,488 (3%) | 1,560 (2%) | 2,571 (1%) | 3,590 (3%) |
| pingap | 1,881 (1%) | 1,718 (3%) | 2,025 (3%) | 2,220 (1%) |
| pingclair | 1,898 (1%) | 1,278 (0%) | 1,941 (2%) | 2,460 (7%) |
| dufs | 1,253 (4%) | 831 (2%) | 1,279 (2%) | 1,578 (3%) |

### Start-up and memory

Lowest to highest of the 12 starts on the four runners.

| Server | Start-up, s | Peak RSS, MB | Threads under taskset |
|---|---|---|---|
| static-web-server | 0.008 to 0.104 | 10 to 11 | 3 |
| simple-http-server | 0.007 to 0.012 | 15 to 16 | 4 |
| dufs | 0.007 to 0.012 | 8 | 90 to 127 |
| www | 0.007 to 0.012 | 28 to 31 | 68 to 107 |
| ferron | 0.008 to 0.044 | 29 to 31 | 8 to 9 |
| pingap | 0.027 to 0.040 | 50 to 53 | 97 to 171 |
| pingclair | 0.048 to 0.067 | 60 to 63 | 12 |
| miniserve | 0.158 to 0.240 | 24 to 25 | 59 to 85 |
| nano-web | 11.6 to 16.8 | 877 to 881 | 5 |

### Through a Cloudflare quick tunnel

Run 49278806589, cloudflared 2026.12.0, one tunnel per job to
`127.0.0.1:8000` with the four servers swapped behind it, two rounds in
opposite order.  Runner 1 reached Cloudflare in SEA, runner 2 in IAD.  Each
request carried its own query string, and Cloudflare answered every `curl`
download with `cf-cache-status: DYNAMIC`.  Columns: one `curl` download of the
6.8 MB file (median of 6, range in parentheses), the same file with wrk and
16 connections (each round), and the small page with wrk and 16 connections
(each round, p50 ms in parentheses).

| Server | 1: curl MB/s | 1: wrk MB/s | 1: small req/s | 2: curl MB/s | 2: wrk MB/s | 2: small req/s |
|---|---|---|---|---|---|---|
| static-web-server | 33.7 (20 to 37) | 102, 96 | 221 (38), 177 (118) | 38.1 (23 to 54) | 97, 98 | 283 (35), 207 (94) |
| nano-web | 21.9 (21 to 33) | 93, 102 | 135 (127), 247 (35) | 41.5 (37 to 46) | 105, 105 | 176 (98), 293 (33) |
| www | 36.2 (23 to 38) | 101, 99 | 136 (127), 137 (126) | 37.5 (23 to 54) | 98, 101 | 177 (98), 174 (99) |
| miniserve | 35.8 (35 to 41) | 99, 104 | 106 (162), 158 (73) | 43.9 (32 to 63) | 97, 94 | 126 (137), 179 (73) |

Through the tunnel every server gives about 100 MB/s with 16 connections
and 20 to 60 MB/s for one download, against 1.9 to 9.4 GB/s on loopback,
and 100 to 300 small pages per second with 16 connections, against 40,000 to
270,000 on loopback with 64 for all but miniserve (1,800).  The differences
between rounds of one server are as large as those between servers.

## Outcome

nano-web is the fastest on loopback in every workload on every runner, 1.7
to 3.1 times the next server, and wrk limited it, so its lead is larger
still.  It reads and compresses the whole site at start (11.6 to 16.8 s,
880 MB), has no Range support, does not redirect a directory without `/`,
and listens on every interface.

Of the servers that read each file from disk when asked for it,
static-web-server and www lead:
static-web-server serves the small page 9 to 18% faster than www on each
runner and the largest file 3 to 15% faster on the three Intel runners;
www serves the random files 25 to 31% faster and the largest file 20%
faster on the AMD runner.  These gaps exceed the spread between rounds,
which stays within 0 to 4% for both on most runners and reaches 7%.  The
runner matters more than any of them: two runners with the same CPU model
(A and C) agreed within 1% on the small page and within 14% on the largest
file, while static-web-server served the small page at 44,780 requests per
second on the AMD EPYC 9V74 and at 116,621 on the Xeon 6973P-C.  The order
of the top three on the small page is the same on all four runners; for the
largest file the AMD runner puts simple-http-server and www ahead of
static-web-server.

Behind a quick tunnel the server does not limit throughput, so the choice
rests on correctness, start-up, and memory.  static-web-server passes every
check, starts in about 10 ms, uses 10 MB, logs only errors by default, and
is the fastest of the servers that pass every check.

### For the workflow template

```yaml
- name: Download static-web-server
  env:
    GH_TOKEN: ${{ github.token }}
  run: |
    gh release download --repo static-web-server/static-web-server \
      --pattern '*-x86_64-unknown-linux-gnu.tar.gz' --output sws.tar.gz
    tar --extract --file=sws.tar.gz --strip-components=1 --wildcards '*/static-web-server'
- name: Serve the site
  run: |
    ./static-web-server --host 127.0.0.1 --port 8000 --root site --index-files index.html \
      >sws.log 2>&1 &
```

With the artifact unpacked into `site/MutopiaProject/`, the site is at
`http://127.0.0.1:8000/MutopiaProject/`.  `--index-files index.html` is the
default, given for clarity; a directory without `/` gets 308 by default
(`--redirect-trailing-slash`).  Give the release tag, such as `v2.44.3`,
after `download` to pin the version.  The pattern matches only the plain
GNU build, not `-gnu-fips`.

## Surprises

- miniserve, dufs, and simple-http-server answer every request on a
  kept-alive connection about 41 ms late (p50 40.96 to 41.00 ms on all
  runners and workloads), so they top out near 1,600 to 2,000 requests per
  second with 64 connections with their CPUs mostly idle.  The delay matches
  Linux's 40 ms delayed ACK.  The earlier session started one `curl` per
  request, so it never reused a connection and could not see it.  Through
  the tunnel miniserve did not stand out from the tunnel's own variation.
- www redirects `/index.html` to its directory (see above).  Five
  collection descriptions in the site's sources link to
  `../collections/<name>/index.html`, and through a tunnel each such link
  costs a round trip.
- pingap's `directory` plugin streams files in 4 KB chunks by default; in a
  local test 64 KB, the value of its own example, raised the throughput for
  a 7 MB file from about 0.75 to 3.5 GB/s, so the benchmark uses 64 KB.
  In the same test pingap did not exit on SIGTERM; the harness kills any
  server still running 3 s after SIGTERM.
- nano-web dropped the final newline of hand-written HTML files in a local
  test; the site's own pages came back byte for byte.
- ferron logs "Error serving HTTP connection: error shutting down
  connection" for each connection wrk closes, about 25 KB per job.
- Requesting two quick tunnels at once, one per runner, got one refused
  with 429 ("Tunnelstore request failed"); a rerun of that job got a tunnel.
  A template that depends on a quick tunnel should retry it.
- `ubuntu-latest` is Ubuntu 26.04.1 now, and its archive has wrk 4.1.0.
