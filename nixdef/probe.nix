# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
{ variant }:
let
  p = import ../nixpkgs { };
  extra =
    {
      plain = { };
      impPrivate.__impureHostDeps = [
        "/private/var/db/timezone"
        "/usr/share/icu"
      ];
      impVar.__impureHostDeps = [ "/var/db/timezone" ];
    }
    .${variant};
in
p.runCommand "nixdef-probe-${variant}" (
  {
    nativeBuildInputs = [
      p.python3
      p.wireshark-cli
      p.jdk
    ];
    __darwinAllowLocalNetworking = true;
  }
  // extra
) ''
  {
    python3 ${./probe.py} all ${p.tzdata}/share/zoneinfo
    cp ${./Probe.java} Probe.java
    java Probe.java
    java -Djava.net.preferIPv4Stack=true Probe.java
  } 2>&1 | tee $out
''
