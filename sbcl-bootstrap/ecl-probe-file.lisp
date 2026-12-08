;;;; SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
;;;;
;;;; SPDX-License-Identifier: 0BSD OR CC0-1.0

;;;; Compiled with COMPILE-FILE, like the files of SBCL's make-host-1

(defconstant +probe-start+ #x09000000)
(defconstant +probe-size+ (ecase 32 (32 (expt 2 29)) (64 (expt 2 30))))
(defun probe-file-end () (+ +probe-start+ +probe-size+))
(defun probe-file-size () +probe-size+)

;;; SBCL's cross-compiler shadows EXPT with this inline function
;;; (src/code/cross-early.lisp), so ECL inlines CL:EXPT with arguments of
;;; known types instead of folding the constant
(declaim (inline wrapped-expt))
(defun wrapped-expt (base power)
  (if (and (rationalp base) (integerp power))
      (cl:expt base power)
      (error "not rational")))
(defun probe-wrapped-28 () (wrapped-expt 2 28))
(defun probe-wrapped-29 () (wrapped-expt 2 29))
(defun probe-wrapped-30 () (wrapped-expt 2 30))
(defun probe-typed (n)
  (declare (type (integer 0 29) n))
  (expt 2 n))
