# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
let
  p = import ./nixpkgs { };
  py = p.python3.withPackages (ps: [ ps.libvirt-python ]);
in
{
  virtnbdbackup = p.virtnbdbackup.overrideAttrs (o: {
    sandboxProbe = "dbg10";
    preInstallCheck = ''
      set +e +o pipefail
      printf 'import libvirt\n' > t.py
      /usr/bin/lldb -b -o "breakpoint set -r OPENSSL_config" -o "breakpoint set -r OPENSSL_init_ssl" -o "breakpoint set -r ^OPENSSL_load_builtin_modules" -o run -o bt -o "continue" -o bt -o "continue" -o bt -- ${py}/bin/python t.py > lldb.out 2>&1
      echo "PROBE lldb rc=$?"
      grep -a "frame #\|stop reason\|Breakpoint\|error" lldb.out | sed 's/^/PROBE lldb: /' | cut -c1-260 > l.out
      head -60 l.out
      echo "PROBE end"
      exit 1
    '';
  });
}
