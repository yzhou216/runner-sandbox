# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
let
  p = import ./nixpkgs { };
in
{
  c-blosc2 = p.c-blosc2.overrideAttrs (o: {
    sandboxProbe = "dbg2";
    postCheck = ''
      cd tests
      bad=0
      for i in $(seq 1 300); do
        ./gen_plugins_corpus /tmp >/dev/null 2>&1 || { bad=$((bad+1)); echo "run $i rc=$?"; }
      done
      echo "PROBE bad=$bad"
    '';
  });
  vlang = p.vlang.overrideAttrs (o: {
    sandboxProbe = "dbg2";
    preInstall = ''
      echo "PROBE PKG_CONFIG_PATH=$PKG_CONFIG_PATH"
      echo "PROBE pkg-config: $(command -v pkg-config)"
      pkg-config --exists sqlite3 && echo "PROBE pkgconfig-found" || echo "PROBE pkgconfig-missing"
      pkg-config --cflags sqlite3 || true
      ls -la /usr/lib/pkgconfig /usr/local/lib/pkgconfig /opt/homebrew/lib/pkgconfig 2>&1 | head -20 || true
      mkdir -p t
      export HOME=$TMPDIR
      ./v -showcc -o t/x cmd/tools/vsqlite.v 2>&1 | tail -30 || true
      exit 1
    '';
  });
  virtnbdbackup = p.virtnbdbackup.overrideAttrs (o: {
    sandboxProbe = "dbg2";
    preInstallCheck = ''
      echo "PROBE start"
      DYLD_PRINT_LIBRARIES=1 $out/bin/virtnbdbackup -V 2>&1 | grep -aE "/usr/lib|libssl|libcrypto|Auto|[0-9]\.[0-9]" | head -80 || true
      echo "PROBE direct python"
      DYLD_PRINT_LIBRARIES=1 $out/bin/virtnbdbackup -V >/dev/null 2>&1; echo "PROBE rc=$?"
    '';
  });
}
