;;;; SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
;;;;
;;;; SPDX-License-Identifier: 0BSD OR CC0-1.0

;;;; Compiled with COMPILE-FILE, like the files of SBCL's make-host-1

(defconstant +probe-start+ #x09000000)
(defconstant +probe-size+ (ecase 32 (32 (expt 2 29)) (64 (expt 2 30))))
(defun probe-file-end () (+ +probe-start+ +probe-size+))
(defun probe-file-size () +probe-size+)
