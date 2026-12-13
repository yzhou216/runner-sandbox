# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Prints the sandbox profile of a build and runs dumpcap under tracing, then
# fails on purpose to keep the log
p:
p.runCommand "dumpcap-debug"
  {
    nativeBuildInputs = [ p.wireshark-cli ];
    sandboxProbe = "sbwire-debug2";
  }
  ''
    set +e
    echo "--- top: $NIX_BUILD_TOP"
    ls -la "$NIX_BUILD_TOP" "$NIX_BUILD_TOP/.." 2>&1 | head -30
    for f in "$NIX_BUILD_TOP"/.sandbox.sb "$NIX_BUILD_TOP"/../.sandbox.sb "$NIX_BUILD_TOP"/*.sb; do
      [ -f "$f" ] && { echo "--- profile $f"; cat "$f"; }
    done
    echo "--- env"; env | sort | head -40
    echo "--- dumpcap -D -v"; dumpcap -D -v; echo "rc=$?"
    echo "--- dumpcap -D, stderr on"; WIRESHARK_LOG_LEVEL=debug dumpcap -D --log-level=debug 2>&1 | tail -20; echo "rc=$?"
    echo "--- otool"; otool -L "$(command -v dumpcap)" 2>&1 | head
    exit 1
  ''
