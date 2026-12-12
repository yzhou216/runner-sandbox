# Python packages failing under sandbox = true on aarch64-darwin

Nixpkgs `a39616e2c1c51a6ce9c7476f98004d7c4723dc06`, packages datalad,
datalad-next, datalad-core, datalad-gooey, heudiconv and deebot-client.

- 48878702736: master.  deebot-client fails with sandbox true and false
  (maturin cannot find codesign, not sandbox related).  datalad builds with
  true (its earlier failure was a timing flake).  datalad-next fails with true
  (HTTP test server cannot bind).
- 48889156056, 48954748227: datalad-next with local networking still failed 5
  shell tests (`ls /etc/passwd` denied) and `__impureHostDeps` for /etc/passwd
  is refused (not in allowed-impure-host-deps).  datalad-core needs local
  networking as well.
- 48970731506: fixed with true: datalad-next, datalad-core, heudiconv ok;
  datalad-gooey fails (keychain access, SecurityServer Mach service).  Fixed
  with false: datalad-next ok.
