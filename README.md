<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Darwin sandbox = true: traccar and kotlin-native

Nixpkgs base a39616e2c1c51a6ce9c7476f98004d7c4723dc06, aarch64-darwin
(`macos-latest`), packages rebuilt with a dummy attribute so they are not
substituted.  `jvm/build.sh` and the workflow are the harness; `jvm/fix.patch`
is the final traccar fix.

| Run | Variant | Sandbox | Result |
| --- | --- | --- | --- |
| 48879057497 | master traccar | true | fail: client cannot connect to the Gradle daemon (EPERM) |
| 48879057497 | master traccar | false | ok |
| 48879057497 | master kotlin-native | true | ok |
| 48954652043 | master traccar, --debug | true | fail: `SocketException: Operation not permitted` in `Net.connect0` to 127.0.0.1 |
| 48968806953 | JAVA_TOOL_OPTIONS=-Djava.net.preferIPv4Stack=true | true | client connects, `checkstyleMain` worker daemon fails the same way |
| 49020003407 | also _JAVA_OPTIONS and JDK_JAVA_OPTIONS | true | worker still fails |
| 49068622865 | IPv4 option + init script for Test + no checkstyle | true | ok |
| 49076272773 | final fix (IPv4 option + no checkstyle) | true | ok |
| 49076272773 | final fix | false | ok |

kotlin-native: the earlier failure was a stale hash for the macos-aarch64
tarball in an r-ryantm bump; master has the correct hash and builds.
