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
    # The probe with a trace: the program tells on standard error when it has
    # started and when it has installed its SIGPIPE handler
    cat > psize-dbg.c << "EOF"
    #include <stdio.h>
    #include <signal.h>
    #include <stdlib.h>
    #include <unistd.h>
    int nw;
    void sigpipe (int sig)
    {
      fprintf (stderr, "%d\n", nw);
      exit (0);
    }
    int main (void)
    {
      char buf[128];
      int i;
      write (2, "started\n", 8);
      for (i = 0; i < 128; i++)
        buf[i] = ' ';
      signal (SIGPIPE, sigpipe);
      write (2, "armed\n", 6);
      nw = 0;
      for (;;)
        nw += write (1, buf, 128);
      return 0;
    }
    EOF
    $CC -o psize-dbg.aux psize-dbg.c
    {
      type sleep
      echo "SHELL=$SHELL"
      echo "bash $BASH_VERSION"
    } >> $out/debug 2>&1
    n=0
    while [ $n -lt 40 ]; do
      start=$(date +%s.%N)
      ./psize-dbg.aux 2> err.$n | sleep 3
      end=$(date +%s.%N)
      echo "$n start=$start end=$end stderr=[$(tr "\n" " " < err.$n)]" >> $out/debug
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
