# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
let
  p = import ./nixpkgs { };
  py = p.python3.withPackages (ps: [ ps.libvirt-python ]);
in
{
  virtnbdbackup = p.virtnbdbackup.overrideAttrs (o: {
    sandboxProbe = "dbg8";
    preInstallCheck = ''
      set +e +o pipefail
      DYLD_PRINT_LIBRARIES=1 ${py}/bin/python -c "import libvirt" > probe.out 2>&1
      grep -a "dyld" probe.out | grep -av "/nix/store\|/usr/lib/system" | sed 's/<[0-9A-F-]*> //; s/^/PROBE nonnix: /' > p1.out
      cat p1.out
      grep -a "libvirt\|ssl\|crypto\|curl\|ssh" probe.out | sed 's/<[0-9A-F-]*> //; s/^/PROBE lib: /' | cut -c1-250 > p2.out
      cat p2.out
      tail -3 probe.out | sed 's/^/PROBE tail: /' | cut -c1-200
      echo "PROBE end"
      exit 1
    '';
  });
}
