# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
let
  p = import ./nixpkgs { };
  py = p.python3.withPackages (ps: [ ps.libvirt-python ]);
in
{
  vlang = p.vlang.overrideAttrs (o: {
    sandboxProbe = "dbg4";
    preInstall = ''
      export HOME=$TMPDIR
      mkdir -p t
      echo "PROBE pkgpath sqlite: $(echo "$PKG_CONFIG_PATH" | tr : '\n' | grep -c sqlite)"
      echo "PROBE pkg-config sqlite3 --cflags: $(pkg-config --cflags sqlite3 2>&1)"
      cat > t/pc.v <<'V'
      $if $pkgconfig('sqlite3') {
        println('PROBE v-pkgconfig YES')
      } $else {
        println('PROBE v-pkgconfig NO')
      }
      V
      sed -i 's/^      //' t/pc.v
      ./v run t/pc.v 2>&1 | cut -c1-300 | tail -5 || true
      ./v -showcc -o t/x cmd/tools/vsqlite 2>&1 | grep -a "PROBE\|sqlite3.h\|-I" | cut -c1-600 | head -5 || true
      echo "PROBE end"
      exit 1
    '';
  });
  virtnbdbackup = p.virtnbdbackup.overrideAttrs (o: {
    sandboxProbe = "dbg4";
    preInstallCheck = ''
      for f in ${p.libvirt}/lib/libvirt.dylib ${py}/lib/python*/site-packages/libvirtmod*.so; do
        echo "PROBE otool $f"
        otool -L "$f" | sed 's/^/PROBE   /' | grep -a "/usr/lib\|/System" || true
      done
      for l in $(otool -L ${p.libvirt}/lib/libvirt.dylib | awk '/\/nix\/store/{print $1}'); do
        if otool -L "$l" | grep -aq "libcrypto\|libssl"; then echo "PROBE dep with ssl: $l"; otool -L "$l" | grep -a "libcrypto\|libssl" | sed 's/^/PROBE     /'; fi
      done
      echo "PROBE done"
    '';
  });
}
