# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  description = "Geospatial hazard processing";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixpkgs-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    crane.url = "github:ipetkov/crane";
  };

  outputs =
    inputs@{
      nixpkgs,
      flake-parts,
      crane,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = nixpkgs.lib.systems.flakeExposed;
      perSystem =
        { pkgs, lib, ... }:
        let
          craneLib = crane.mkLib pkgs;
          # Cargo sources, the Scheme files and guides built into geoai, and the
          # test data
          cargoFiles = lib.fileset.unions [
            (craneLib.fileset.commonCargoSources ./.)
            (lib.fileset.fileFilter (file: file.hasExt "scm") ./.)
            ./doc
            ./tests/data
          ];
          src = lib.fileset.toSource {
            root = ./.;
            fileset = cargoFiles;
          };
          arguments = {
            inherit src;
            strictDeps = true;
            # The build script of PyO3, which the Python bindings use, looks
            # for an interpreter
            nativeBuildInputs = with pkgs; [ python3 ];
          };
          crate = arguments // {
            cargoArtifacts = craneLib.buildDepsOnly arguments;
          };
          geoai = craneLib.buildPackage (crate // { doCheck = false; });
          # Python bindings, built by maturin from the shared Cargo.lock
          python = pkgs.python3Packages.buildPythonPackage {
            pname = "geoai";
            version = (lib.importTOML ./python/Cargo.toml).package.version;
            pyproject = true;
            src = lib.fileset.toSource {
              root = ./.;
              fileset = lib.fileset.unions [
                cargoFiles
                ./python
              ];
            };
            cargoDeps = pkgs.rustPlatform.importCargoLock { lockFile = ./Cargo.lock; };
            buildAndTestSubdir = "python";
            nativeBuildInputs = with pkgs; [
              pkg-config
              rustPlatform.cargoSetupHook
              rustPlatform.maturinBuildHook
            ];
            # AWS-LC for the TLS of object stores, and zstd for the tiff
            # crate, which cargoSetupHook has aws-lc-sys and zstd-sys link
            # from the system through pkg-config rather than build
            buildInputs = with pkgs; [
              aws-lc
              zstd
            ];
            nativeCheckInputs = with pkgs.python3Packages; [
              numpy
              pytestCheckHook
            ];
            enabledTestPaths = [ "python/tests" ];
            pythonImportsCheck = [ "geoai" ];
            doCheck = false;
          };
        in
        {
          packages = {
            default = geoai;
            inherit python;
          };

          checks = {
            cargo-clippy = craneLib.cargoClippy (
              crate // { cargoClippyExtraArgs = "--workspace --all-targets -- --deny warnings"; }
            );

            cargo-test = craneLib.cargoTest crate;

            cargo-fmt = craneLib.cargoFmt { inherit src; };

            python-tests = python.overridePythonAttrs { doCheck = true; };

            rumdl = pkgs.runCommand "rumdl-check" { nativeBuildInputs = [ pkgs.rumdl ]; } ''
              cd ${./.}
              rumdl check --no-cache .
              touch $out
            '';

            reuse = pkgs.runCommand "reuse-lint" { nativeBuildInputs = [ pkgs.reuse ]; } ''
              reuse --root ${./.} lint
              touch $out
            '';
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            storage = pkgs.testers.runNixOSTest (import ./tests/storage.nix { inherit pkgs geoai python; });
          };

          devShells.default = pkgs.mkShell {
            packages =
              (with pkgs; [
                git-lfs
                maturin
                reuse
                rumdl
              ])
              ++ [
                (pkgs.python3.withPackages (packages: [
                  packages.numpy
                  packages.pytest
                ]))
              ];
            shellHook = ''
              git config core.hooksPath .githooks
            '';
          };
        };
    };
}
