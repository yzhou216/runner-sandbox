# nixpkgs: 578 widely used packages built with strictDeps = true, compared with their cached builds

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

The second round of a strictDeps sweep of nixpkgs.  The candidates are the
stdenv packages of nixpkgs-unstable 478c8314389e with at least five direct
dependents in the CI attribute set, that do not set strictDeps on master,
staging or staging-next, are not in an open strictDeps pull request, were not
probed in the first round, and are in cache.nixos.org.  Very heavy builds
(WebKitGTK, VTK, ROOT, QEMU, MariaDB and a few more), Haskell tools and
binary SDKs were left out.

`strictdeps/probe.nix` builds each package with
`overrideAttrs { strictDeps = true; }` and compares it with the cached build:
the direct references of every output and the files of every output except
`debug`.  `strictdeps/run.sh <batch>` runs one batch of
`strictdeps/batches/` and records `same`, `diff`, `fail`, `cmp-fail` or
`unbuilt` in `results/status.tsv`, with the comparison reports and the logs
of failed builds in the `results-<batch>` artifact.

## Runs

- 47443536777, cancelled: `nix-build` skipped the attributes with dots in
  their names (`qt5.qtsvg`), so the probes became a list.
- 47445440135, all 24 `ubuntu-latest` jobs succeeded, the longest batch in
  46 minutes.

## Outcome

`strictdeps/results/status.tsv` has the status of all 578 packages, and
`strictdeps/results/diff-class.tsv` sorts the 90 differences.

| Status | Packages |
| --- | --- |
| same | 445 |
| diff | 90 |
| fail | 43 |

Of the differences, 45 lose only the `bash` reference (installed scripts
keep unpatched shebangs), 9 lose only `gobject-introspection-wrapped`, a
build tool that leaked into wrappers, 2 lose both, and 34 lose or change
something else, such as the QML parts of most qt5 modules, Vala bindings,
plugins, translations and programs found at configure time.
