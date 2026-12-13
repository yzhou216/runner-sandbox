# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs dumpcap -D in a build that asks for /usr/share/icu as an impure host
# dependency, and fails on purpose to keep the log
p:
p.runCommand "dumpcap-icu"
  {
    nativeBuildInputs = [ p.wireshark-cli ];
    __impureHostDeps = [ "/usr/share/icu" ];
    sandboxProbe = "sbwire-icu";
  }
  ''
    set +e
    ls /usr/share/icu | head -3
    dumpcap -D; echo "rc=$?"
    exit 1
  ''
