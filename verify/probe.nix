# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Run the pipe size probe of bash 5.3 (builtins/psize.sh) many times in the
# environment of the minimal-bootstrap bash build, idle and under load.
# Usage: nix build -f probe.nix --argstr nixpkgs <path> [--arg runs 20]
{
  nixpkgs,
  runs ? 20,
}:
let
  pkgs = import nixpkgs { system = "x86_64-linux"; };
  attrs = pkgs.minimal-bootstrap.bash.drvAttrs;
  probe = ''
    # Probe
    mkdir $out
    cd builtins
    make CC="$CC" psize.aux
    run() {
      i=0
      while [ $i -lt ${toString runs} ]; do
        echo "$1 $(bash ./psize.sh | grep PIPESIZE)" >> $out/results
        i=$((i + 1))
      done
    }
    run idle
    n=0
    while [ $n -lt 48 ]; do
      (while :; do :; done) &
      n=$((n + 1))
    done
    run load
    kill $(jobs -p) || true
    ( trap "" PIPE; run sigpipe-ignored )
    exit 0
    # Build
  '';
in
derivation (
  attrs
  // {
    name = "bash-psize-probe";
    buildCommand = builtins.replaceStrings [ "# Build\n" ] [ probe ] attrs.buildCommand;
  }
)
