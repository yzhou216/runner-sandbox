# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Run the pipe size probe of bash 5.3 (builtins/psize.sh) many times in the
# environment of the minimal-bootstrap bash build, idle, under load, and with
# SIGPIPE ignored.  The program is psize.c with trace output on standard error
# and an alarm, and the pipeline is the one of psize.sh.
# Usage: nix build -f probe.nix --argstr nixpkgs <path> [--arg runs 20]
{
  nixpkgs,
  runs ? 40,
  variant ? "idle",
}:
let
  pkgs = import nixpkgs { system = "x86_64-linux"; };
  attrs = pkgs.minimal-bootstrap.bash.drvAttrs;
  probe = ''
    # Probe
    set +x
    mkdir $out
    cd builtins
    cat > psize-dbg.c << "EOF"
    #include <stdio.h>
    #include <signal.h>
    #include <stdlib.h>
    #include <unistd.h>
    #include <errno.h>
    int nw, nerr, lasterr;
    void sigpipe (int sig)
    {
      fprintf (stderr, "%d\n", nw);
      exit (0);
    }
    void hung (int sig)
    {
      fprintf (stderr, "hung nw=%d errors=%d errno=%d\n", nw, nerr, lasterr);
      exit (1);
    }
    int main (void)
    {
      char buf[128];
      int i, n;
      write (3, "started\n", 8);
      for (i = 0; i < 128; i++)
        buf[i] = ' ';
      signal (SIGPIPE, sigpipe);
      signal (SIGALRM, hung);
      alarm (10);
      write (3, "armed\n", 6);
      nw = 0;
      for (;;)
        {
          n = write (1, buf, 128);
          if (n < 0)
            {
              nerr++;
              lasterr = errno;
            }
          else
            nw += n;
        }
      return 0;
    }
    EOF
    $CC -o psize-dbg.aux psize-dbg.c
    make CC="$CC" psize.aux
    psizesh() {
      n=0
      while [ $n -lt ${toString runs} ]; do
        echo "psizesh $n $(bash ./psize.sh | grep PIPESIZE)" | tee -a $out/debug >&2
        n=$((n + 1))
      done
    }
    {
      type sleep
      echo "SHELL=$SHELL"
      echo "bash $BASH_VERSION"
    } >> $out/debug 2>&1
    run() {
      n=0
      while [ $n -lt ${toString runs} ]; do
        start=$(date +%s.%N)
        ./psize-dbg.aux 2> err.$n 3> trace.$n | sleep 3
        # The test of psize.sh, right after the pipeline
        if [ -s err.$n ]; then imm=nonempty; else imm=EMPTY; fi
        end=$(date +%s.%N)
        sleep 1
        echo "$1 $n start=$start end=$end immediately=$imm later=[$(tr "\n" " " < err.$n)] trace=[$(tr "\n" " " < trace.$n)]" | tee -a $out/debug >&2
        n=$((n + 1))
      done
    }
    case ${variant} in
      idle) run idle; psizesh ;;
      load)
        pids=""
        n=0
        while [ $n -lt 6 ]; do
          (while :; do :; done) &
          pids="$pids $!"
          n=$((n + 1))
        done
        run load
        kill -9 $pids
        ;;
      sigpipe-ignored) ( trap "" PIPE; run sigpipe-ignored ) ;;
    esac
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
