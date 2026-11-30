#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Scenario of NixOS/nixpkgs#473661 and #281604 for the rustup of nixpkgs at a
# revision: install a toolchain with one build of rustup (r1), switch to a
# second build (r2), delete r1 from the store, and use the toolchain again.
# The pr variant also breaks the toolchain's symlinks to the store and checks
# that rustup repairs them.  Each check is listed in results/summary.tsv with
# the expected and the actual outcome, and the script fails on a mismatch.
#
# Usage: run.sh <master|pr> <nixpkgs revision>
set -euo pipefail

variant=$1
rev=$2
root=$PWD
res=$root/results
mkdir -p "$res"
: > "$res/summary.tsv"
mismatch=0

# check <name> <pass|fail|info> <command...>
check() {
	local name=$1 expect=$2 got
	shift 2
	if "$@" > "$res/$name.log" 2>&1; then got=pass; else got=fail; fi
	printf '%s\t%s\t%s\n' "$name" "$expect" "$got" >> "$res/summary.tsv"
	if [ "$expect" != info ] && [ "$expect" != "$got" ]; then
		mismatch=1
		tail -n 30 "$res/$name.log"
	fi
}

# Expected outcome for master, then for pr
expect() {
	if [ "$variant" = master ]; then echo "$1"; else echo "$2"; fi
}

build() {
	local log=$res/build-$1.log
	shift
	nix build -L --out-link "$@" > "$log" 2>&1 || { tail -n 100 "$log"; exit 1; }
}

build r1 "$root/r1" "github:NixOS/nixpkgs/$rev#rustup"
build r2 "$root/r2" --impure -f "$root/rustup/second.nix" --argstr rev "$rev"
r1=$(readlink -f "$root/r1")
r2=$(readlink -f "$root/r2")
nix_store=$(command -v nix-store)

export RUSTUP_HOME=$root/home/rustup CARGO_HOME=$root/home/cargo
triple=$(uname -m)-unknown-linux-gnu
tc=$RUSTUP_HOME/toolchains/stable-$triple
gccld=$tc/lib/rustlib/$triple/bin/gcc-ld
links=$tc/lib/rustlib/nix-support
manifest=$root/hello/Cargo.toml
# Link through the toolchain's ld.lld wrapper on every architecture, as
# rustc does by default on x86_64-linux
export RUSTFLAGS="-Clink-arg=-fuse-ld=lld -Clink-arg=-B$gccld"

with_r1() { PATH=$r1/bin:$PATH "$@"; }
with_r2() { PATH=$r2/bin:$PATH "$@"; }

dump() {
	local f
	{
		echo "r1=$r1"
		echo "r2=$r2"
		for f in "$tc"/bin/* "$tc/lib/rustlib/$triple/bin/rust-lld"; do
			[ -f "$f" ] && [ ! -L "$f" ] || continue
			printf '%s: ' "${f#"$tc"/}"
			readelf -l "$f" | grep -o 'interpreter: [^]]*' || echo '(no interpreter)'
		done
		for f in "$tc"/lib/*.so; do
			printf '%s: ' "${f#"$tc"/}"
			readelf -d "$f" | grep -E 'RUNPATH|RPATH' || echo '(no runpath)'
		done
		echo '--- gcc-ld'
		ls -l "$gccld" || true
		echo '--- gcc-ld/ld.lld'
		cat "$gccld/ld.lld" || true
		echo '--- nix-support'
		ls -l "$links" || true
	} > "$res/paths-$1.txt" 2>&1
}

no_store_refs() {
	local n
	n=$(grep -rlF /nix/store "$tc" | tee /dev/stderr | wc -l)
	[ "$n" -eq 0 ]
}

links_point_at_r2() {
	ls -l "$links"
	[ "$(readlink "$links/ld-wrapper.sh")" = "$r2/nix-support/ld-wrapper.sh" ] &&
		[ -e "$links/ld.so" ] && [ -e "$links/lib" ]
}

# Why the store keeps r1 once its out-link is gone
why_alive() {
	local pids p
	nix-store -q --roots "$r1"
	echo '--- referrers'
	nix-store -q --referrers "$r1"
	echo '--- settings'
	nix config show | grep -E '^keep-'
	echo '--- processes'
	pids=$(sudo grep -lF "$r1" /proc/[0-9]*/environ /proc/[0-9]*/maps 2>/dev/null |
		cut -d/ -f3 | sort -u)
	for p in $pids; do ps -o pid,ppid,etime,args -p "$p" | tail -n +2; done
	sudo ls -l /proc/[0-9]*/exe /proc/[0-9]*/cwd 2>/dev/null | grep -F "$r1" || true
}

hello() {
	cargo clean --manifest-path "$manifest"
	cargo run --manifest-path "$manifest"
}

check install pass with_r1 rustup toolchain install stable --profile minimal
check default pass with_r1 rustup default stable
dump installed
check no-store-refs "$(expect fail pass)" no_store_refs
check new pass with_r1 cargo new --vcs none "$root/hello"
check hello-r1 pass with_r1 hello
check lld-r1 pass "$gccld/ld.lld" --version

check proxy-r2 pass with_r2 rustc -vV
dump switched
rm "$root/r1"
check why-alive info why_alive
check delete-r1 info sudo "$nix_store" --delete "$r1"
if [ -e "$r1" ]; then
	check delete-r1-forced pass sudo "$nix_store" --delete --ignore-liveness "$r1"
fi
check r1-gone pass test ! -e "$r1"
dump deleted
check hello-after-gc "$(expect fail pass)" with_r2 hello
check lld-after-gc "$(expect fail pass)" "$gccld/ld.lld" --version
check clippy-after-gc pass with_r2 bash -c \
	'rustup component add clippy && cargo clippy --manifest-path "$1"' _ "$manifest"

if [ "$variant" = pr ]; then
	check links-r2 pass links_point_at_r2
	# Dangling links, as after a garbage collection of the last rustup used
	gone=/nix/store/00000000000000000000000000000000-gone
	for l in ld.so lib ld-wrapper.sh; do ln -sfn "$gone/$l" "$links/$l"; done
	check direct-dangling fail "$tc/bin/rustc" -vV
	check proxy-repairs pass with_r2 rustc -vV
	check links-repaired pass links_point_at_r2
	check hello-repaired pass with_r2 hello

	# Valid link that another rustup would have made, in a toolchain the user
	# cannot write to, such as a shared RUSTUP_HOME
	ld=$(readlink "$links/ld.so")
	ln -sfn "/nix/var/..${ld#/nix}" "$links/ld.so"
	chmod a-w "$links"
	check readonly-direct pass "$tc/bin/rustc" -vV
	check readonly-proxy info with_r2 rustc -vV
	chmod u+w "$links"
	check readonly-restored pass with_r2 rustc -vV
fi

# RUSTUP_HOME moved elsewhere, as some XDG guides suggest
moved=$root/home/moved
moved_gccld=$moved/toolchains/stable-$triple/lib/rustlib/$triple/bin/gcc-ld
mv "$RUSTUP_HOME" "$moved"
in_moved() {
	RUSTUP_HOME=$moved RUSTFLAGS="-Clink-arg=-fuse-ld=lld -Clink-arg=-B$moved_gccld" \
		with_r2 "$@"
}
check moved-rustc info in_moved rustc -vV
check moved-hello info in_moved hello

column -t "$res/summary.tsv"
exit "$mismatch"
