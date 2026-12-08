;;; SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
;;;
;;; SPDX-License-Identifier: 0BSD OR CC0-1.0

;;; Compares two boot files with $fasl-file-equal?, which the fixpoint check
;;; of the Chez Scheme build uses.  It matches the unique names of gensyms
;;; between the two files, since they are random in each session.  Prints
;;; "same" or "differs" with the first difference and exits with 0 or 1.
;;;
;;;   scheme --script fasl-equal.ss <file1> <file2>

(let ([args (command-line-arguments)])
  (let ([a (car args)] [b (cadr args)])
    (guard (c [#t (printf "differs: ~a ~a: " a b)
                  (display-condition c)
                  (newline)
                  (exit 1)])
      (#%$fasl-file-equal? a b #t)
      (printf "same: ~a ~a~%" a b))))
