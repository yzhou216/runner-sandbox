# cinq cargo test on FreeBSD 15.1, r25-final1 tip against master

Runner: ubuntu-latest with vmactions/freebsd-vm (FreeBSD 15.1 amd64, pkg Rust), debug `cargo test --locked`.

- Run 46567149085 (first push): master 1763 passed, 0 failed, 5 ignored; the tip job hung at copy-back.
- Run 46573739030: master green; tip 1767 passed, 0 failed, 5 ignored, then copy-back failed (rsync of the multi-GB target directory dropped).
