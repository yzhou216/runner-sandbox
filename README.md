# libvirt, python3Packages.libvirt and virtnbdbackup on aarch64-darwin with sandbox = true

Nixpkgs a39616e2c1c51a6ce9c7476f98004d7c4723dc06, macos-latest runners.

- Run 49125033091 (master): libvirt ok; python3Packages.libvirt and
  virtnbdbackup fail with `sandbox = true` (`import libvirt` exits 1 with
  LibreSSL "Auto configuration failed" for `/private/etc/ssl/openssl.cnf`),
  all ok with `sandbox = false`.
- Run 49125844810 (probe): `otool -L` shows libvirt.0.dylib linked to Nixpkgs
  curl, but Python already has `/usr/lib/libcurl.4.dylib` loaded through
  Apple frameworks.  libvirt.0.dylib is linked with `-Wl,-flat_namespace`
  (libvirt meson.build, Darwin), so `curl_global_init` binds to the first
  loaded image, Apple's.  Under `sandbox-exec` denying `/private/etc/ssl`,
  `import libvirt` exits 1; unsandboxed it exits 0.
- Run 49127652342: removing the flag entirely builds but breaks 8 of the
  libvirt tests (they interpose symbols), with sandbox true and false.
- Run 49129486032 (fix: keep the flag for the tests, relink without it in
  preInstall): libvirt, python3Packages.libvirt and virtnbdbackup ok with
  sandbox true and false.
