#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Checks every commit of the branch series in REPO after BASE, the commits
# of master that the fold rewrote:
# nix flake check, which builds rv64_emu with the -O2 of the hardening of
# Nixpkgs and runs the golden tests, agree.sh, the REUSE lint and treefmt,
# the warnings of that build, and make check in the development shell of
# the commit, under qemu-riscv64.  Each commit gets one line in the log,
# followed by the failing output if there is any.
#
# Usage: check-commits.sh <log>
set -uo pipefail
log=$1
work=$(mktemp -d)
ulimit -c 0

: >"$log"
for c in $(git -C "$REPO" rev-list --reverse "$BASE"..series); do
	flake="git+file://$REPO?rev=$c"
	if nix flake check -L "$flake" >"$work/flake.log" 2>&1; then
		cases=$(grep -o 'All [0-9]* cases passed' "$work/flake.log" | head -1)
		agree=$(grep -c 'agree: ' "$work/flake.log")
		nix_result="flake check passed, $cases, $agree agree"
	else
		nix_result="FLAKE CHECK FAILED"
	fi
	nix_warnings=$(nix log "$flake#rv64_emu" 2>/dev/null | grep -c 'warning:')

	rm -rf "$work/tree" && mkdir "$work/tree"
	git -C "$REPO" archive "$c" | tar -x -C "$work/tree"
	if ! nix develop "$flake" --command make -C "$work/tree" \
		>"$work/build.log" 2>&1; then
		make_result="MAKE FAILED"
	elif ! grep -q "^check:" "$work/tree/Makefile"; then
		make_result="make built it, no check target yet"
	elif nix develop "$flake" --command make -C "$work/tree" check \
		RUN=qemu-riscv64 >"$work/check.log" 2>&1; then
		make_result="make check: $(grep -o 'All [0-9]* cases passed' "$work/check.log")"
	else
		make_result="MAKE CHECK FAILED"
	fi
	make_warnings=$(grep -c 'warning:' "$work/build.log")
	case $nix_warnings$make_warnings in 00) ;; *) make_result="$make_result, WARNINGS FAILED" ;; esac

	printf '%s %-56s | %s (warnings: %s) | %s (warnings: %s)\n' \
		"$(git -C "$REPO" log -1 --format=%h "$c")" \
		"$(git -C "$REPO" log -1 --format=%s "$c" | cut -c1-56)" \
		"$nix_result" "$nix_warnings" "$make_result" "$make_warnings" >>"$log"
	case $nix_result in *FAILED*) grep -E 'error|differ|FAIL|^-|^\+' "$work/flake.log" | head -40 >>"$log" ;; esac
	case $make_result in *FAILED*) cat "$work/build.log" "$work/check.log" | grep -v '^agree' | tail -40 >>"$log" ;; esac
done

# Fail if any commit failed a check
! grep -q 'FAILED' "$log"
