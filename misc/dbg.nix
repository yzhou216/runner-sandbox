# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
let
  p = import ./nixpkgs { };
  py = p.python3.withPackages (ps: [ ps.libvirt-python ]);
in
{
  virtnbdbackup = p.virtnbdbackup.overrideAttrs (o: {
    sandboxProbe = "dbg11";
    preInstallCheck = ''
      set +e +o pipefail
      cat > hook.c <<'C'
      #include <execinfo.h>
      #include <stdlib.h>
      #include <unistd.h>
      static void my_exit(int c) {
        void *b[64];
        int n = backtrace(b, 64);
        backtrace_symbols_fd(b, n, 2);
        _exit(c);
      }
      __attribute__((used)) static struct { const void *r; const void *o; } interp[]
        __attribute__((section("__DATA,__interpose"))) = { { (void *)my_exit, (void *)exit } };
      C
      sed -i 's/^      //' hook.c
      cc -dynamiclib -o hook.dylib hook.c 2>&1 | sed 's/^/PROBE cc: /'
      printf 'import libvirt\n' > t.py
      DYLD_INSERT_LIBRARIES=$PWD/hook.dylib ${py}/bin/python t.py > bt.out 2>&1
      echo "PROBE rc=$?"
      grep -a "^[0-9]" bt.out | sed 's/^/PROBE bt: /' | cut -c1-230 > b.out
      head -40 b.out
      echo "PROBE end"
      exit 1
    '';
  });
}
