# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
let
  p = import ./nixpkgs { };
  py = p.python3.withPackages (ps: [ ps.libvirt-python ]);
in
{
  virtnbdbackup = p.virtnbdbackup.overrideAttrs (o: {
    sandboxProbe = "dbg9";
    preInstallCheck = ''
      set +e +o pipefail
      DYLD_PRINT_LIBRARIES=1 ${py}/bin/python -c "import libvirt" > probe.out 2>&1
      sed 's/<[0-9A-F-]*> //; s/dyld\[[0-9]*\]: //' probe.out > pr.out
      n=$(grep -an "libcrypto\|libssl" pr.out | head -1 | cut -d: -f1)
      echo "PROBE first ssl line: $n of $(wc -l < pr.out)"
      if [ -n "$n" ]; then
        sed -n "$((n>12?n-12:1)),$((n+3))p" pr.out | sed 's/^/PROBE ctx: /' | cut -c1-200
      fi
      grep -an "nix/store.*\(libvirt\|curl\|ssh\|gnutls\|ssl\|crypto\)" pr.out | sed 's/^/PROBE nixlib: /' | cut -c1-200 | head -20
      echo "PROBE end"
      exit 1
    '';
  });
}
