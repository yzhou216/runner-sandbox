# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
let
  p = import ./nixpkgs { };
  py = p.python3.withPackages (
    ps: with ps; [
      libvirt-python
      libnbd
      lxml
      paramiko
      lz4
      tqdm
      colorlog
      typing-extensions
    ]
  );
in
{
  vlang = p.vlang.overrideAttrs (o: {
    sandboxProbe = "dbg3";
    preInstall = ''
      export HOME=$TMPDIR
      mkdir -p t
      echo "PROBE vsqlite"
      ./v -showcc -o t/x cmd/tools/vsqlite 2>&1 | cut -c1-400 | tail -40 || true
      echo "PROBE end"
      exit 1
    '';
  });
  virtnbdbackup = p.virtnbdbackup.overrideAttrs (o: {
    sandboxProbe = "dbg3";
    preInstallCheck = ''
      echo "PROBE start"
      rc=0; $out/bin/virtnbdbackup -V > probe.out 2>&1 || rc=$?; echo "PROBE rc=$rc"
      sed 's/^/PROBE out: /' probe.out | cut -c1-300 | head -20
      for m in libvirt nbd lxml.etree paramiko lz4.frame tqdm colorlog libvirtnbdbackup; do
        ${py}/bin/python -c "import $m" >probe2.out 2>&1 && r=0 || r=$?; echo "PROBE import $m rc=$r"
        sed 's/^/PROBE   /' probe2.out | cut -c1-300 | head -5
      done
      echo "PROBE done"
    '';
  });
}
