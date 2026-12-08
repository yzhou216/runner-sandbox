#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: armv7l.sh <tree> <phase>
#
# Builds SBCL for armv7l-linux natively, in AArch32 mode, from the Nixpkgs
# tree ./<tree> (new: ECL bootstrap if the tree drops the armv7l-linux
# binary, old: SBCL binary bootstrap).  Each phase is one workflow step, so
# the run shows how far the build got: check, stdenv, deps, sbcl, run.
set -euo pipefail
tree=$1 phase=$2
args=(--argstr system armv7l-linux)
mkdir -p logs

timed() {
  local name=$1 start
  shift
  start=$(date +%s)
  "$@" 2>&1 | tee "logs/$name.log"
  echo "$name took $(( ($(date +%s) - start) / 60 )) minutes" | tee -a logs/time.txt
}

case $phase in
  check)
    drv=$(nix-instantiate "./$tree" "${args[@]}" -A sbcl)
    echo "$drv" | tee logs/drv.txt
    nix-store -qR "$drv" | grep -E -- '-(ecl|sbcl)[^/]*\.drv$' | tee logs/chain.txt
    ;;
  stdenv)
    timed stdenv nix-build "./$tree" "${args[@]}" -A stdenv --no-out-link
    ;;
  deps)
    if grep -q -- '-ecl-' logs/chain.txt; then
      timed deps nix-build "./$tree" "${args[@]}" -A ecl --no-out-link
    else
      timed deps nix-store -r "$(grep -- '-sbcl-bootstrap-' logs/chain.txt)"
    fi
    ;;
  sbcl)
    timed sbcl nix-build "./$tree" "${args[@]}" -A sbcl -o result
    ;;
  run)
    file -L result/bin/sbcl | tee logs/file.txt
    grep -q 'ELF 32-bit LSB.*ARM' logs/file.txt
    result/bin/sbcl --version | tee logs/version.txt
    result/bin/sbcl --non-interactive --no-userinit --no-sysinit \
      --eval '(print (list (lisp-implementation-version) (machine-type) (software-type)))' \
      --eval '(print *features*)' \
      --eval '(print (funcall (compile nil (quote (lambda (n) (let ((a 1)) (dotimes (i n a) (setf a (* a (1+ i)))))))) 30))' \
      2>&1 | tee logs/run.txt
    grep -q '265252859812191058636308480000000' logs/run.txt
    timed packages nix-build "./$tree" "${args[@]}" --keep-going -o result-pkg \
      -A sbclPackages.alexandria -A sbclPackages.cl-ppcre
    ;;
esac
