# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs tshark and dumpcap in a build and fails on purpose to keep the log
p:
p.runCommand "tshark-debug"
  {
    nativeBuildInputs = [ p.wireshark-cli ];
    sandboxProbe = "sbwire-debug";
  }
  ''
    set +e
    id
    ls -l /dev/bpf* /dev/null | head
    ifconfig -l
    echo "--- tshark -D"; tshark -D; echo "rc=$?"
    echo "--- dumpcap -D"; dumpcap -D; echo "rc=$?"
    echo "--- dumpcap -D -M"; dumpcap -D -M; echo "rc=$?"
    echo "--- dumpcap -i lo0 -c1 -w /dev/null"; dumpcap -i lo0 -c1 -a duration:2 -w /dev/null; echo "rc=$?"
    echo "--- tshark -D with WIRESHARK_LOG_LEVEL"; WIRESHARK_LOG_LEVEL=debug tshark -D 2>&1 | head -50
    exit 1
  ''
