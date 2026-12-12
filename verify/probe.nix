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
    set +x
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
    # The probe step by step: exit status of both sides of the pipe, and the
    # standard error that psize.sh reads
    {
      type sleep
      echo "SHELL=$SHELL"
      echo "bash $BASH_VERSION"
    } >> $out/debug 2>&1
    n=0
    while [ $n -lt 40 ]; do
      start=$(date +%s.%N)
      ./psize.aux 2> err.$n | sleep 3
      st0=''${PIPESTATUS[0]}
      st1=''${PIPESTATUS[1]}
      end=$(date +%s.%N)
      echo "$n psize=$st0 sleep=$st1 start=$start end=$end stderr=[$(cat err.$n)]" >> $out/debug
      n=$((n + 1))
    done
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
