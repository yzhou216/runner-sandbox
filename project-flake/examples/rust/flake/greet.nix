# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# greet for the system of the Nixpkgs whose callPackage calls this, so that
# the Nixpkgs of another system cross-builds the same package
{
  lib,
  rustPlatform,
  crate,
}:
rustPlatform.buildRustPackage {
  pname = crate.name;
  inherit (crate) version;

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../Cargo.toml
      ../Cargo.lock
      ../src
    ];
  };

  cargoLock.lockFile = ../Cargo.lock;

  meta = {
    inherit (crate) description;
    license = with lib.licenses; [
      bsd0
      cc0
    ];
    mainProgram = crate.name;
  };
}
