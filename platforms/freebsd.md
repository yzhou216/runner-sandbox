<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# FreeBSD

GitHub has no FreeBSD runners, but `vmactions/freebsd-vm` runs a FreeBSD
virtual machine on a GNU/Linux runner: amd64 under KVM, and aarch64 emulated,
which is several times slower.  The action copies the workspace into the
machine before `run` and back after it, so files that `run` writes there can
be uploaded:

```yaml
- uses: vmactions/freebsd-vm@v1
  with:
    release: '15.1'
    arch: x86_64
    envs: 'NAME OTHER' # Variables of the job to pass in
    prepare: pkg install -y bash git rust
    run: |
      cargo test --locked > test.log 2>&1 || true
```

- The emulated aarch64 machine damages data now and then between `sshd` and
  the program that writes it.  In 120 copies of a 104 MB file by each tool,
  `rsync` failed 7 times and said so, while `scp` left 14 copies and `tar`
  over `ssh` 31 damaged in silence; no copy that `rsync` finished was
  damaged.  For large inputs,
  start the machine with `sync: no`, copy with `rsync` up to three times, and
  run later steps inside the machine with `shell: freebsd {0}`:

  ```yaml
  - uses: vmactions/freebsd-vm@v1
    with:
      arch: aarch64
      sync: no
      prepare: pkg install -y rsync
  - run: |
      for _ in 1 2 3; do
        rsync -a -e ssh input.tar freebsd:/tmp/ && break
      done
  - shell: freebsd {0}
    run: tar -xf /tmp/input.tar -C /tmp
  ```

- A VNET jail takes the network away from a program without touching the
  runner's:

  ```sh
  jail -c name=nonet path=/ vnet persist
  jexec nonet ifconfig lo0 inet 127.0.0.1/8 up
  jexec nonet <program> &
  jexec nonet ifconfig lo0 inet 127.0.0.1 -alias # Loopback gone
  jail -r nonet
  ```

- The machine has no sound card.  A program that opens ALSA prints errors
  unless `~/.asoundrc` names a null PCM (see the note on it in
  [linux.md](linux.md)).
- The copy into the machine fails now and then for no fault of the project;
  rerun the failed job.
