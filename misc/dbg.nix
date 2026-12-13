# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
let
  p = import ./nixpkgs { };
in
{
  vlang = p.vlang.overrideAttrs (o: {
    sandboxProbe = "dbg5";
    preInstall = ''
      export HOME=$TMPDIR
      mkdir -p t
      cat ${p.lib.getDev p.sqlite}/lib/pkgconfig/sqlite3.pc | sed 's/^/PROBE pc: /'
      cat > t/pc.v <<'V'
      import v.pkgconfig
      fn main() {
        pkgconfig.load('sqlite3', pkgconfig.Options{}) or { println('PROBE load error: ''${err}') return }
        println('PROBE load ok')
        pc := pkgconfig.load('sqlite3', pkgconfig.Options{}) or { return }
        println('PROBE cflags ''${pc.cflags}')
      }
      V
      ./v -d trace_pkgconfig_add_path run t/pc.v 2>&1 | sed 's/^/PROBE v: /' | cut -c1-300 | tail -40 || true
      echo "PROBE end"
      exit 1
    '';
  });
}
