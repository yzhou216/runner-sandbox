;;;; SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
;;;;
;;;; SPDX-License-Identifier: 0BSD OR CC0-1.0

;;;; Finds which operation turns 2^29 into a negative number in ECL on
;;;; i686-linux, where SBCL's genesis computes the end of the dynamic space
;;;; as #x09000000 + 2^29 and gets -#x17000000.  Prints one line per probe:
;;;; OK or BAD, the expression, and its value.

(defvar *bad* 0)
(defmacro probe (form expected)
  `(let ((value ,form))
     (unless (eql value ,expected) (incf *bad*))
     (format t "~:[BAD~;OK ~] ~S => ~S~%" (eql value ,expected) ',form value)))

(format t "~A ~A, most-positive-fixnum ~S~%"
        (lisp-implementation-type) (lisp-implementation-version)
        most-positive-fixnum)
(probe (expt 2 29) 536870912)
(probe (expt 2 30) 1073741824)
(probe (ash 1 29) 536870912)
(probe (* 2 (expt 2 28)) 536870912)
(probe (1+ most-positive-fixnum) 536870912)
(probe (+ most-positive-fixnum 1) 536870912)
(probe (+ #x09000000 (expt 2 29)) #x29000000)
(probe (+ #x09000000 536870912) #x29000000)
(probe #x20000000 536870912)
(probe (read-from-string "#x20000000") 536870912)
(probe (read-from-string "536870912") 536870912)
(probe (ecase 32 (32 (expt 2 29)) (64 (expt 2 30))) 536870912)

(defconstant +start+ #x09000000)
(defconstant +size+ (ecase 32 (32 (expt 2 29)) (64 (expt 2 30))))
(probe +size+ 536870912)
(probe (+ +start+ +size+) #x29000000)
(defun interpreted-end () (+ +start+ +size+))
(probe (interpreted-end) #x29000000)
(compile 'interpreted-end)
(probe (interpreted-end) #x29000000)
(probe (funcall (compile nil '(lambda () (expt 2 29)))) 536870912)
(probe (funcall (compile nil '(lambda () 536870912))) 536870912)
(probe (funcall (compile nil '(lambda (x) (+ x 1))) most-positive-fixnum) 536870912)
(probe (funcall (compile nil '(lambda (x) (1+ x))) most-positive-fixnum) 536870912)

(load (compile-file (merge-pathnames "ecl-probe-file.lisp" *load-truename*)
                    :output-file "/tmp/ecl-probe-file.fas"))
(probe (probe-file-size) 536870912)
(probe (probe-file-end) #x29000000)

(format t "~D bad~%" *bad*)
(ext:quit (if (zerop *bad*) 0 1))
