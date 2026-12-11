<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# geoai

geoai computes hazard rasters, such as earthquake hazard classes, from
geospatial inputs and writes them as GeoTIFF files.  Hazards are defined in
Scheme, so adding one requires no change to geoai.

## Using geoai with an AI agent

On macOS or Linux, paste this into a terminal:

```sh
curl -sSf https://codeberg.org/yiyu/geoai/raw/branch/master/install.sh | sh
```

Then start a new session of Claude Code, Codex, or another AI agent, and ask
it for a hazard map.  The command installs geoai in `~/.geoai` and the geoai
skill, which teaches agents to use it; run it again to update both.
[install.sh](install.sh) explains what it does and how to remove geoai.
Windows is not supported yet.

## Getting started

Building requires a Rust toolchain, and the test data requires Git LFS.

```sh
git lfs pull
cargo run --release -- list
cargo run --release -- run earthquake earthquake.tif \
  --input pga=tests/data/PGA_250y.tif
cargo run --release -- info earthquake.tif
cargo test
```

`nix flake check` runs the checks of the pre-push hook in `.githooks`: Clippy,
the tests, and the formatting, Markdown, and licensing checks.  `nix develop`
enables the hook and provides Git LFS and the Markdown and licensing tools.

## Documentation

- [Hazards](doc/hazards.md): running hazards and defining new ones.
- [Python](doc/python.md): building pipelines and hazards in Python scripts.
- [Guides](doc/guides): how to use the Python package, task by task, also
  printed by `python -m geoai guide`.
- [Storage](doc/storage.md): files in object stores such as S3, and how
  the geoai service keeps rasters and their metadata.
- [Architecture](doc/architecture.md): the modules, how data flows between
  them, and where each kind of change belongs.
- [Glossary](doc/glossary.md): the terms of geoai and of geospatial work
  used throughout.

## License

The source code is licensed under the GNU Affero General Public License,
version 3 or later, and the documentation and build files under 0BSD or
CC0-1.0.  Each file declares its license following the REUSE specification.
