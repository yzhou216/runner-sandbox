# Darwin: concurrent python313 and python314 builds of aiounifi and pymodbus with fixed test ports

Nixpkgs a39616e2c1c5, aarch64-darwin (macos-latest), `sandbox = true`.  One
`nix-build` builds the py313 and py314 variants of both packages together.
`ports/fix.patch` makes the aiounifi websocket test and the pymodbus
`test_ServerStop` bind free ports.

- Run 48955769885: master failed (address already in use), fixed passed.
