<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Darwin sandbox = true: Gradle builds cannot reach their daemon or workers

Nixpkgs base a39616e2c1c51a6ce9c7476f98004d7c4723dc06, aarch64-darwin
(`macos-latest`).  Packages are rebuilt with a dummy attribute so they are not
substituted.  `gradle/build.sh` and `gradle/shard-*.txt` are the probe,
`gradle/exp.sh` with `gradle/proj*` the Seatbelt experiment, `gradle/count.sh`
the rebuild count, and `gradle/fix.patch` is the final patch (a setup-hook
change plus `__darwinAllowLocalNetworking` for six packages).

Cause: the sandbox allows loopback only for `(remote ip "localhost:*")`.
Java opens dual-stack IPv6 sockets and connects to 127.0.0.1 as
`::ffff:127.0.0.1`, which the profile refuses (EPERM).  Seatbelt cannot name
the mapped address (`host must be * or localhost`).  Gradle forks a
single-use daemon even with `--no-daemon` (Nix sets no matching JVM
arguments), and the client cannot connect to it.  Test workers hit the same
refusal.  Gradle worker daemons (Checkstyle, PMD, CodeNarc) start with an
empty environment, so `JAVA_TOOL_OPTIONS` does not reach them.

Fix: on Darwin the Gradle setup hook exports
`JAVA_TOOL_OPTIONS=-Djava.net.preferIPv4Stack=true` and passes an init script
that disables Checkstyle, PMD and CodeNarc tasks.  With the IPv4 stack, `::1`
cannot be bound (`IPv6 protocol family unavailable`).

| Run | What | Result |
| --- | --- | --- |
| 49101045033 | sandbox-exec profile, project with `org.gradle.jvmargs`, env variants | all fail: client cannot connect; `JAVA_TOOL_OPTIONS` fixes client and test workers, not Checkstyle workers; GRADLE_OPTS and `systemProp` do not help |
| 49123935993 | same, plus init script variants | disabling Checkstyle works |
| 49104938215 | worker daemon environment | worker daemon has 4 environment variables and no `java.net.preferIPv4Stack` |
| 49127590540 | project with Checkstyle, PMD, CodeNarc | init script disabling the three: build succeeds |
| 49140766142 | extra profile rules | only `*` allows the mapped address |
| 49106664081 | master, sandbox true, shard a (17) | 15 fail (14 daemon connection, jextract and jspecify missing the flag), signal-cli ok (gradle_9) |
| 49110160897 | env-only patch, shard a | 13 ok; failing: gpx-animator (Checkstyle), jspecify, jextract (no flag), pkl-lsp (30 minute timeout, passed later) |
| 49123959127 | env-only patch, shard b | 8 ok; cie-middleware-linux and mucommander broken on Darwin; java-hamcrest, rhino, simple-binary-encoding, procyon missing the flag; traccar Checkstyle |
| 49127590536 | final patch, shard d | jspecify, jextract, gpx-animator, java-hamcrest, rhino, simple-binary-encoding, procyon, traccar, pkl-lsp ok; atlauncher broken on Darwin |
| 49129275510 | final patch, sandbox true, shards c and e | e: 21 ok; c: 11 ok, key fails, mindustry, scenic-view, slimevr-server broken on Darwin |
| 49137420337 | final patch, sandbox false, shards e and f | all ok except key |
| 49137420337 | master, sandbox true, shard g | key, traccar, gpx-animator fail |
| 49140744168 | master, sandbox false, key | fails the same (`/var/empty/.key` not writable by the build user), so not sandbox related |
| 49132139531 | rebuild count | aarch64-darwin 94 attributes change (93 plus `release-checks`), x86_64-linux only `release-checks` |
