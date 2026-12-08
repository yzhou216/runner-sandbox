#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: build.sh <tree> <attr> [packages]
#
# Builds pkgsi686Linux.<attr> from the Nixpkgs tree ./<tree> (new: ECL
# bootstrap, old: SBCL binary bootstrap), checks which bootstrap Lisp its
# derivation uses, runs the result, and records a hash of every output file
# with the output's own store path hash masked out.  With "packages", it also
# builds a few sbclPackages and the passthru tests, and loads a system.
set -euo pipefail
tree=$1 attr=$2 packages=${3:-}
mkdir -p logs

drv=$(nix-instantiate "./$tree" -A "pkgsi686Linux.$attr")
echo "$drv" | tee logs/drv.txt
nix-store -qR "$drv" | grep -E -- '-(ecl|sbcl)[^/]*\.drv$' | tee logs/chain.txt
case $tree in
  new)
    if grep -q -- '-sbcl-bootstrap-' logs/chain.txt; then
      echo "$attr still depends on the SBCL binary bootstrap"
      exit 1
    fi
    grep -q -- '-ecl-' logs/chain.txt
    ;;
  old)
    grep -q -- '-sbcl-bootstrap-' logs/chain.txt
    ;;
esac

start=$(date +%s)
nix-build "./$tree" -A "pkgsi686Linux.$attr" -o result 2>&1 | tee logs/build.log
echo "$attr built in $(( ($(date +%s) - start) / 60 )) minutes" | tee logs/time.txt

out=$(readlink -f result)
file -L result/bin/sbcl | tee logs/file.txt
grep -q 'ELF 32-bit LSB.*Intel 80386' logs/file.txt
result/bin/sbcl --version | tee logs/version.txt
result/bin/sbcl --non-interactive --no-userinit --no-sysinit \
  --eval '(print (list (lisp-implementation-version) (machine-type) (software-type)))' \
  --eval '(print sb-impl:+internal-features+)' \
  --eval '(print *features*)' \
  --eval '(print (funcall (compile nil (quote (lambda (n) (let ((a 1)) (dotimes (i n a) (setf a (* a (1+ i)))))))) 30))' \
  2>&1 | tee logs/run.txt
grep -q '265252859812191058636308480000000' logs/run.txt

hash=$(basename "$out" | cut -c1-32)
(cd "$out" && find . -type f | LC_ALL=C sort | while read -r f; do
  printf '%s  %s\n' \
    "$(LC_ALL=C sed "s/$hash/OUTHASHOUTHASHOUTHASHOUTHASHOUTH/g" "$f" | sha256sum | cut -d' ' -f1)" \
    "$f"
done) > logs/files.txt
wc -l logs/files.txt

if [[ $packages == packages ]]; then
  start=$(date +%s)
  nix-build "./$tree" --keep-going -o result-pkg \
    -A pkgsi686Linux.sbclPackages.alexandria \
    -A pkgsi686Linux.sbclPackages.cl-ppcre \
    -A pkgsi686Linux.sbclPackages.cffi \
    -A "pkgsi686Linux.$attr.tests" 2>&1 | tee logs/packages.log
  echo "packages built in $(( ($(date +%s) - start) / 60 )) minutes" | tee -a logs/time.txt
  for r in result-pkg*; do
    echo "$r -> $(readlink "$r")"
  done | tee logs/packages.txt

  nix-build -o result-wp -E \
    "(import ./$tree { system = \"i686-linux\"; }).$attr.withPackages (p: [ p.alexandria p.cl-ppcre p.cffi ])" \
    2>&1 | tee logs/with-packages.log
  result-wp/bin/sbcl --non-interactive \
    --eval '(require :asdf)' \
    --eval '(asdf:load-system :cl-ppcre)' \
    --eval '(asdf:load-system :alexandria)' \
    --eval '(asdf:load-system :cffi)' \
    --eval '(print (cl-ppcre:split "," "a,b,c"))' \
    --eval '(print (alexandria:iota 5))' \
    --eval '(print (cffi:foreign-funcall "strlen" :string "hello" :int))' \
    2>&1 | tee logs/with-packages-run.txt
  grep -q '("a" "b" "c")' logs/with-packages-run.txt
  grep -q '(0 1 2 3 4)' logs/with-packages-run.txt
  grep -q '^5 *$' logs/with-packages-run.txt
fi
