#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Reproduces the Darwin sandbox refusal of IPv4-mapped IPv6 loopback
# connections with Gradle, under sandbox-exec with the loopback rules of
# Nix's profile, and tries ways to make every JVM that Gradle forks use IPv4.
# Variants come from gradle/variants.txt: name, environment assignments, extra
# lines for GRADLE_USER_HOME/gradle.properties, and extra Gradle arguments,
# separated by tabs.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
top=$PWD
mkdir -p "$top/results" "$top/nixpkgs"

curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C "$top/nixpkgs"
gradle=$(nix-build --no-out-link -E "(import $top/nixpkgs { }).${GRADLE_ATTR:-gradle}")
jdk=$(nix-build --no-out-link -E "(import $top/nixpkgs { }).jdk")
echo "gradle: $gradle jdk: $jdk"
"$gradle/bin/gradle" --version

profile='(version 1)
(allow default)
(deny network*)
(allow network* (remote ip "localhost:*"))
(allow network-inbound (local ip "*:*"))
(allow network-bind (local ip "*:*"))
(allow network-outbound (remote unix-socket))'
sb() { sandbox-exec -p "$profile" "$@"; }

# Plain Java check of what the profile allows
for opt in "" "-Djava.net.preferIPv4Stack=true"; do
  echo "== Net.java opts='$opt' sandboxed" | tee -a "$top/results/net.txt"
  sb "$jdk/bin/java" $opt "$here/Net.java" 2>&1 | tee -a "$top/results/net.txt"
  echo "== Net.java opts='$opt' unsandboxed" | tee -a "$top/results/net.txt"
  "$jdk/bin/java" $opt "$here/Net.java" 2>&1 | tee -a "$top/results/net.txt"
done

# Could the profile allow the IPv4-mapped address instead?
for rule in '(allow network* (remote ip "::ffff:127.0.0.1:*"))' '(allow network* (remote ip "[::ffff:127.0.0.1]:*"))' '(allow network* (remote ip "::ffff:7f00:1:*"))' '(allow network* (remote ip6 "::ffff:127.0.0.1:*"))' '(allow network* (remote ip "*:*"))'; do
  echo "== extra rule: $rule" | tee -a "$top/results/mapped.txt"
  sandbox-exec -p "$profile
$rule" "$jdk/bin/java" "$here/Net.java" 2>&1 | head -4 | tee -a "$top/results/mapped.txt"
done

# Warm the dependency cache without the sandbox
export GRADLE_USER_HOME_BASE=$top/guh-base
rm -rf "$top/p0" && cp -R "$here/proj" "$top/p0"
(cd "$top/p0" && GRADLE_USER_HOME=$GRADLE_USER_HOME_BASE "$gradle/bin/gradle" --no-daemon -Dorg.gradle.console=plain build) \
  >"$top/results/warm.log" 2>&1 || { tail -50 "$top/results/warm.log"; exit 1; }

# Which environment variables and properties reach a Gradle worker daemon
diag() {
  name=$1; shift
  rm -f /tmp/diag-worker.txt
  rm -rf "$top/pd" && cp -R "$here/proj" "$top/pd"
  (cd "$top/pd" && env "$@" GRADLE_USER_HOME="$top/guh-diag" \
    "$gradle/bin/gradle" --offline --no-daemon -Dorg.gradle.console=plain -Dxdiag.cli=cli diag) >"$top/results/diag-$name.log" 2>&1
  { echo "== diag $name: $*"; cat /tmp/diag-worker.txt; } 2>&1 | tee -a "$top/results/diag.txt"
}
rm -rf "$top/guh-diag" && cp -R "$GRADLE_USER_HOME_BASE" "$top/guh-diag"
printf '%s\n' 'systemProp.xdiag.sysprop=sys' >>"$top/guh-diag/gradle.properties"
printf '%s\n' 'org.gradle.jvmargs=-Xmx512m -Dxdiag.jvmargs=jv -Dfile.encoding=UTF-8 -XX:+UseParallelGC' >>"$top/guh-diag/gradle.properties"
diag all FOO=1 JAVA_TOOL_OPTIONS=-Dxdiag.tool=1 JDK_JAVA_OPTIONS=-Dxdiag.jdk=1 _JAVA_OPTIONS=-Dxdiag.under=1 GRADLE_OPTS=-Dxdiag.go=1
while IFS=$'\t' read -r name envs props args project; do
  [ -n "$name" ] || continue
  case $name in \#*) continue ;; esac
  echo "=== variant $name"
  guh=$top/guh-$name
  rm -rf "$guh" "$top/p-$name" && cp -R "$GRADLE_USER_HOME_BASE" "$guh" && cp -R "$here/${project:-proj}" "$top/p-$name"
  [ "$props" = - ] || printf "%b\n" "$props" >>"$guh/gradle.properties"
  [ "$envs" = - ] && envs=
  [ "$args" = - ] && args=
  args=${args//@HERE@/$here}
  [ "$project" = - ] && project=
  log=$top/results/$name.log
  start=$(date +%s)
  # shellcheck disable=SC2086
  (cd "$top/p-$name" && sb env GRADLE_USER_HOME="$guh" $envs \
    "$gradle/bin/gradle" --offline --no-daemon --continue -Dorg.gradle.console=plain $args build) >"$log" 2>&1
  rc=$?
  {
    printf '%s\trc=%s\t%ss\n' "$name" "$rc" "$(($(date +%s) - start))"
    command grep -aE '^> Task :(checkstyle|test|compileJava)|FAILED|BUILD|Operation not permitted|Could not connect' "$log" | sort | uniq -c | sed 's/^/    /'
  } | tee -a "$top/results/summary.txt"
done <"$here/variants.txt"

# Does a copied java binary get its own java.home?
shim=$top/shimjdk
rm -rf "$shim" && mkdir -p "$shim/bin" && cp "$jdk/bin/java" "$shim/bin/java"
for d in lib conf legal release; do [ -e "$jdk/$d" ] && ln -s "$jdk/$d" "$shim/$d"; done
"$shim/bin/java" -XshowSettings:properties -version 2>&1 | command grep -a "java.home" | tee -a "$top/results/shim.txt"
echo "real: $("$jdk/bin/java" -XshowSettings:properties -version 2>&1 | command grep -a java.home)" | tee -a "$top/results/shim.txt"
