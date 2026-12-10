#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Cross-compiles chez for aarch64-linux from ./new and ./old and runs the
# results with QEMU.  A failing build of ./old (master) is recorded and does
# not stop the run; a failing build of ./new does.  Also records the derivation
# paths of the native chez and racket-minimal of ./new.
set -euo pipefail
mkdir -p logs
attr=pkgsCross.aarch64-multiplatform.chez

# Boot directories of the Chez source: only the machine types listed here can
# skip the creation of boot files via pb
src=$(nix-build ./old -A "$attr.src" --no-out-link)
ls "$src/boot" | tee logs/source-boot-dirs.txt

# The native derivations that earlier runs built, unchanged by this session
for a in racket-bc chez racket-minimal racket; do
  echo "$a $(nix-instantiate ./new -A "$a")" | tee -a logs/new-drvs.txt
done

smoke() {
  tree=$1
  out=result-cross-$tree
  "$out/bin/scheme" --version 2>&1 | tee "logs/cross-$tree-version.txt"
  cat > logs/smoke.ss <<'SS'
(import (chezscheme))
(define (fib n) (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))
(define (check what ok)
  (printf "~a: ~a~%" what (if ok "ok" "FAILED"))
  (unless ok (exit 1)))
(printf "machine-type ~a~%" (machine-type))
(check "machine-type" (eq? (machine-type) 'tarm64le))
(check "fib" (= (fib 25) 75025))
(check "bignum" (= (expt 3 200) (apply * (make-list 200 3))))
(check "flonum" (< (abs (- (sqrt 2.0) 1.4142135623730951)) 1e-15))
(check "string port" (string=? (with-output-to-string (lambda () (write '(a "b" #\c 1.5))))
                              "(a \"b\" #\\c 1.5)"))
(check "eval" (= (eval '(let loop ([i 0] [s 0]) (if (= i 1000) s (loop (+ i 1) (+ s i))))) 499500))
(check "interpret" (= (interpret '(+ 1 2)) 3))
(check "syntax-case"
       (equal? (eval '(let () (define-syntax swap! (syntax-rules () [(_ a b) (let ([t a]) (set! a b) (set! b t))]))
                        (let ([x 1] [y 2]) (swap! x y) (list x y))))
               '(2 1)))
(check "threads"
       (let ([m (make-mutex)] [n 0] [done (make-condition)])
         (let loop ([i 0])
           (when (< i 4)
             (fork-thread (lambda () (with-mutex m (set! n (+ n 1)) (condition-broadcast done))))
             (loop (+ i 1))))
         (with-mutex m (let wait () (when (< n 4) (condition-wait done m) (wait))))
         (= n 4)))
(check "ffi"
       (begin (load-shared-object "libc.so.6")
              (let ([getpid (foreign-procedure "getpid" () int)]) (> (getpid) 0))))
(check "compile-file and load"
       (begin
         (call-with-output-file "smoke-lib.ss" (lambda (p) (write '(define (smoke-square x) (* x x)) p)) 'replace)
         (compile-file "smoke-lib.ss")
         (load "smoke-lib.so")
         (= ((eval 'smoke-square) 12) 144)))
(check "fasl round trip"
       (let ([data (list 1 "two" 'three (vector 4 5) 6.5 (expt 7 40))])
         (call-with-port (open-file-output-port "smoke.fasl" (file-options no-fail))
           (lambda (p) (fasl-write data p)))
         (equal? data (call-with-port (open-file-input-port "smoke.fasl") fasl-read))))
(check "heap and collect" (begin (collect) (collect-request-handler) #t))
(check "library"
       (equal? (eval '(let () (import (rnrs)) (vector->list (vector-map (lambda (x) (* x x)) '#(1 2 3)))))
               '(1 4 9)))
SS
  "$out/bin/scheme" --script logs/smoke.ss 2>&1 | tee "logs/cross-$tree-smoke.txt"
  sha256sum "$out"/lib/csv*/tarm64le/*.boot | tee "logs/cross-$tree-boot-sha256.txt"
}

for tree in new old; do
  start=$(date +%s)
  # -K keeps the build directory of a failed build for its configure logs
  if nix-build "./$tree" -A "$attr" -o "result-cross-$tree" -K 2>&1 | tee "logs/cross-$tree.log"; then
    echo "$tree $attr built in $((($(date +%s) - start) / 60)) minutes" | tee -a logs/times.txt
    grep -aE 'Configuring for|via pb|Writing .*\.boot' "logs/cross-$tree.log" |
      tee "logs/cross-$tree-configure.txt"
    smoke "$tree"
  else
    echo "$tree $attr FAILED after $((($(date +%s) - start) / 60)) minutes" | tee -a logs/times.txt
    grep -aE 'Configuring for|via pb|checking boot|configure failed' "logs/cross-$tree.log" |
      tee "logs/cross-$tree-configure.txt"
    # Collect the logs the failing configure scripts left behind
    sudo find /nix/var/nix/builds /tmp -xdev \( -path '*/pb/zlib/configure.log' -o -path '*/pb/*/config.log' \) 2>/dev/null |
      while read -r f; do
        sudo cp "$f" "logs/cross-$tree-$(echo "$f" | tr / _)"
      done
    [ "$tree" = old ] || exit 1
  fi
done
