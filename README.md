<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs fast-hdbscan and sigwood on aarch64-darwin, sandbox = true

Nixpkgs `ffe36659378b50e3d306c0ca799b43d2078b7c34`, `macos-latest`, one job
per variant, fix in `fasthdbscan/fix.patch`.

- Run 49146864378, master: fast-hdbscan and sigwood fail (tests
  `test_cannot_link_knn_graph_path[plscan_matrix-euclidean-31]` and
  `[plscan_matrix-cosine-2]`).
- Run 49146864378, fixed: both ok.
