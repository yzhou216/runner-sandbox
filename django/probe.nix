# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
{ variant }:
let
  p = import ../nixpkgs { };
  extra =
    {
      plain = { };
      varDb = {
        __impureHostDeps = [ "/var/db/timezone" ];
      };
      varDbProp = {
        __propagatedImpureHostDeps = [ "/var/db/timezone/zoneinfo" ];
      };
    }
    .${variant};
in
p.runCommand "tzprobe-${variant}" (
  {
    nativeBuildInputs = [ p.python3Minimal ];
  }
  // extra
) ''
  python3 ${./probe.py} ${p.tzdata}/share/zoneinfo | tee $out
''
