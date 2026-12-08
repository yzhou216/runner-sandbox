#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# One step of the native x86_64-freebsd build, run as root in the FreeBSD
# virtual machine from the workspace.  It installs Nix 2.35.6 with the
# getmntinfo fix of NixOS/nix#16543, from the x86_64-freebsd installer tarball
# that ghc-bootstrap-freebsd-nix.yml built (nix-tarball, $NIX_TARBALL_SHA256),
# as a multi-user installation with the sandbox on: Nixpkgs supports FreeBSD
# builds only in the sandbox (nixpkgs#547080), which needs Nix 2.35, and
# FreeBSD's port is 2.32.  A test build (sandbox-test.nix) must show the jail
# before anything else builds.  Then it builds $ATTRS of gnu-config/targets.nix
# from the yzhou216/nixpkgs tree at $REV until $DEADLINE (seconds since the
# epoch), with the store paths of the steps before (cache-in, if any) and
# cache.nixos.org's sources as substitutes, and checks what it built
# (logs/checks.txt).  Last, it copies every store path into the binary cache
# cache-out, unless $SAVE is false, and writes the outcome to result.txt: done,
# more (cut off at the deadline) or failed.
set -euo pipefail

nix_version=2.35.6

workspace=$PWD
mkdir -p "$workspace/logs"
echo failed > "$workspace/result.txt"

# Prepended to /etc/nix/nix.conf by the installer, which adds the build users.
# Without sandbox-fallback, a build that cannot get its jail fails instead of
# running outside it.
substituters=https://cache.nixos.org
if [ -d "$workspace/cache-in" ]; then
  substituters="file://$workspace/cache-in?trusted=true&priority=10 $substituters"
fi
cat > /tmp/nix-extra.conf <<EOC
sandbox = true
sandbox-fallback = false
experimental-features = nix-command
substituters = $substituters
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=
max-jobs = 2
cores = 4
log-lines = 80
EOC

# Core dumps go to /var/cores, for the backtraces after the build.  In step 2
# of run 47816865904 the daemon died while substituting from cache-in.
mkdir -p /var/cores
sysctl kern.corefile=/var/cores/%N.%P.core > /dev/null

tarball=$workspace/nix-tarball/nix-$nix_version-x86_64-freebsd.tar.xz
[ "$(sha256 -q "$tarball")" = "$NIX_TARBALL_SHA256" ]
tar -xJf "$tarball" -C /tmp
(
  cd "/tmp/nix-$nix_version-x86_64-freebsd"
  ./install --daemon --yes --no-channel-add --no-modify-profile --daemon-user-count 8 \
    --nix-extra-conf-file /tmp/nix-extra.conf > "$workspace/logs/install.log" 2>&1
) || { tail -n 40 "$workspace/logs/install.log"; exit 1; }
export PATH=/nix/var/nix/profiles/default/bin:$PATH
export NIX_REMOTE=daemon
nix --version
service nix-daemon status
nix config show | grep -E '^(sandbox|sandbox-fallback|sandbox-paths|substituters|build-users-group|system|max-jobs|cores|ssl-cert-file) '
[ "$(nix config show sandbox)" = true ]
[ "$(nix config show sandbox-fallback)" = false ]

# The test prints what it found to the build log, which nix-build shows
nix-build --no-out-link --argstr nonce "$(date +%s)" "$workspace/freebsd/sandbox-test.nix"

# Memory, disk and load every ten minutes
(
  while sleep 600; do
    pagesize=$(sysctl -n hw.pagesize)
    free=$(($(sysctl -n vm.stats.vm.v_free_count) * pagesize / 1048576))
    echo "[res] $(date -u +%T) free ${free}M, disk $(df -h / | awk 'NR == 2 { print $3 " used, " $4 " free" }'), load $(sysctl -n vm.loadavg)"
    echo "[res] building: $(jls path | sed -n 's|.*/\([^/]*\)\.drv\.chroot.*|\1|p' | cut -c 34- | tr '\n' ' ')"
  done
) &
reslog=$!
# Its sleep keeps open the output that ssh waits on, so the sleep is killed
# first, which also ends the loop.
stop_reslog() {
  pkill -P "$reslog" 2> /dev/null || true
  kill "$reslog" 2> /dev/null || true
}
trap stop_reslog EXIT

fetch -q -o /tmp/nixpkgs.tar.gz "https://github.com/yzhou216/nixpkgs/archive/$REV.tar.gz"
mkdir /tmp/nixpkgs
tar -xzf /tmp/nixpkgs.tar.gz -C /tmp/nixpkgs --strip-components 1
targets=(--arg nixpkgs /tmp/nixpkgs "$workspace/gnu-config/targets.nix")

args=()
for attr in $ATTRS; do args+=(-A "$attr"); done
nix-build --dry-run "${targets[@]}" "${args[@]}" 2>&1 | grep -E 'will be (built|fetched)' || true

left=$((DEADLINE - $(date +%s)))
[ "$left" -gt 60 ] || left=60
echo "building for at most $((left / 60)) minutes"
rc=0
timeout "$left" nix-build -Q --keep-going --no-out-link "${targets[@]}" "${args[@]}" 2>&1 |
  tee "$workspace/logs/nix-build.log" || rc=$?
case $rc in
  0) result="done" ;;
  124) result="more" ;;
  *) result="failed" ;;
esac
echo "nix-build exited with $rc: $result"
stop_reslog

# What the built attributes show, for those that a step has built: the
# config.guess that automake and libtool install and the #! line it has, and
# whether a closure holds the bootstrap tools (bootstrap-archive), which the
# final stdenv's packages must not.  GMP 6.1.2's build log must show the hook
# replacing its config.guess.
{
  for attr in $ATTRS; do
    outs=$(nix-build --no-out-link --max-jobs 0 "${targets[@]}" -A "$attr" 2> /dev/null) || {
      echo "$attr: not built"
      continue
    }
    for out in $outs; do
      echo "$attr: $out"
      find "$out/" -name config.guess | while read -r guess; do
        echo "  $guess: $(head -n 1 "$guess")"
      done
      boot=$(nix-store -qR "$out" | grep -c -- '-bootstrap-archive' || true)
      echo "  closure: $(nix-store -qR "$out" | wc -l) paths, $boot of them bootstrap-archive"
    done
    if [ "$attr" = gmp612 ]; then
      nix-store -l "$(nix-instantiate "${targets[@]}" -A gmp612 2> /dev/null)" | grep -E 'Updating Autotools|^checking (build|host) system' | sed 's/^/  log: /' || true
    fi
  done
} 2>&1 | tee "$workspace/logs/checks.txt" || true

# What the kernel says about processes killed by signals, and a backtrace of
# every thread of each core dump
dmesg | grep -E 'exited on signal|out of swap|killed' | tail -n 20 || true
for core in /var/cores/*.core; do
  [ -e "$core" ] || continue
  name=$(basename "$core")
  exe=$(realpath "/nix/var/nix/profiles/default/bin/${name%%.*}" 2> /dev/null) || exe=
  target=()
  [ -z "$exe" ] || target=("$exe")
  echo "core dump $core of ${exe:-an unknown program}"
  timeout -k 10 300 lldb --batch "${target[@]}" -c "$core" -o 'thread backtrace all' 2>&1 |
    grep -vE '^\(lldb\)' | head -n 300 || true
done

# The build logs, and every store path for the next step.  cache-out starts
# as cache-in, so that the paths of the steps before that no build of this
# step fetched are kept too.
cp -R /nix/var/log/nix/drvs "$workspace/logs/" 2> /dev/null || true
if [ "${SAVE:-true}" = true ]; then
  start=$(date +%s)
  if [ -d "$workspace/cache-in" ]; then
    mv "$workspace/cache-in" "$workspace/cache-out"
  fi
  nix copy --all --to "file://$workspace/cache-out?compression=zstd"
  echo "cache-out: $(find "$workspace/cache-out" -name '*.narinfo' | wc -l) paths, $(du -sh "$workspace/cache-out" | cut -f1), in $((($(date +%s) - start) / 60)) minutes"
fi
df -h /
echo "$result" > "$workspace/result.txt"
