<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# geoai's object storage before its pull request, on four platforms and in NixOS virtual machines

`geoai/` is a snapshot of
[yiyu/geoai](https://codeberg.org/yiyu/geoai) pull request 10, branch
`t3/object-storage-tiff-files` at 1275a11, on master at 94ad9d2.  The pull
request lets geoai read and write rasters named by URLs, such as
`s3://bucket/flood.tif`, from the command line and from Python.  An object
is downloaded to a temporary file, which the reader of master reads lazily
when it is large, and an output is written to a temporary file and then
uploaded.  Two further commits check out the guides with LF line endings
and run the NixOS test as the flake check `storage`.  `.gitattributes`
keeps only the line-ending rule, so that the test data is stored as plain
files rather than through Git LFS.  geoai ignores its `flake.lock`, so the
runs resolved nixpkgs-unstable aa99475 (2026-12-10).

The workflow has three jobs:

- `flake-check`: `nix flake check` on the snapshot with KVM, Python tests
  included.  Its check `storage`, `geoai/tests/storage.nix`, runs two NixOS
  virtual machines: `storage` runs Garage behind nginx with TLS from a test
  CA; `client` trusts the CA through `security.pki` and runs geoai, its
  Python package, s5cmd, and GDAL.  It extends the test of branch
  `geoai/2026-11-26-object-storage-vm`.
- `native`, on ubuntu-latest, ubuntu-24.04-arm, macos-latest, and
  windows-latest: `cargo test`, `geoai info` on GDAL's `byte.tif` over HTTPS
  and on a tile of AWS's public `elevation-tiles-prod` bucket without
  credentials, then the Python package installed with pip, its pytest
  suite, and `geoai.read_grid` on the HTTPS file.
- `windows-master`: every Rust test of master at 94ad9d2 on Windows, to tell
  failures of master from those of the change.

## Result

Run 49018494442 (commit 72ce53c):

| Job | Outcome |
| --- | --- |
| `flake-check` | passed, NixOS test script 96 seconds |
| `native (ubuntu-latest)` | passed |
| `native (ubuntu-24.04-arm)` | passed |
| `native (macos-latest)` | passed |
| `native (windows-latest)` | storage, HTTPS, S3, and Python passed; 2 Rust tests failed, below |
| `windows-master` | failed: master fails the same 2 Rust tests |

The subtests of `storage`:

- Earthquake outputs written to S3 equal those written to disk (`cmp`), with
  inputs from local disk, S3, and an HTTPS server, and with `--like` an S3
  object.
- `geoai run` read `PGA_250y.tif` from S3 once and from the HTTPS server once.
- A Python script read the grid of an S3 object, evaluated the earthquake
  hazard on an S3 input, and wrote an S3 output equal to the CLI's.
- A 55 MB output went up in several parts, each and the completion 200.
- `geoai info` downloaded an object once and gave the same text as for its
  local copy, and `gdalinfo /vsis3/` read it with range requests (206).
- With `GEOAI_MAX_MEMORY=64MB`, under which the 313 MB images are decoded a
  chunk at a time, `geoai info` on an object gave the same text, and
  `geoai run` with an S3 input wrote an S3 output equal to the local one.
- A missing object, a wrong secret key, and a bundle without the test CA in
  `SSL_CERT_FILE` failed with `not found`, `403 Forbidden`, and
  `invalid peer certificate: UnknownIssuer`.

## Windows failures

Neither touches storage:

- `tests/catalog.rs` `files_may_require_the_same_library` asserts that an
  error names `library/common.scm`, which Windows prints as
  `library\common.scm`.  `windows-master` fails it the same way.
- `tests/cli.rs` `later_hazards_replace_earlier_ones` points
  `XDG_CONFIG_HOME` at its user directory, which geoai follows only on POSIX
  systems; Windows uses `%APPDATA%`.  `windows-master` fails it the same way.

## Earlier runs

Run 48970264588 (commit 95b3d9e) tested the same tree before the storage
commit made `sample_rows` fail with the error of the first failing pixel in
row order, with the same results.

Run 48886986713 (commit 4efc892) tested 2626bc3 without the two changes,
with the NixOS test in a job of its own.  The results were the same, except
that two Python tests of master failed on Windows:
`test_every_guide_is_in_the_package` and
`test_the_start_guide_names_every_guide`.  The checkout gave the guides
CRLF line endings, which `include_str!` embeds in the package.

Run 48862803527 (commit 1f0bb78) tested 28883d3, the change on master at
fde4816, with the same results as run 48886986713.  Run 47091095476 (commit
b496f74) tested the change on master at 844a6a2, when objects were
downloaded into memory: every job passed but those of Windows, which failed
the two Rust tests above.  Run 47087320964 (commit 14e4a31) ran pytest
after a plain `pip install`, so Python imported the sources in
`geoai/python`, which lack the built module.
