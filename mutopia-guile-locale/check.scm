;; -*- coding: utf-8 -*-
;; SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
;;
;; SPDX-License-Identifier: 0BSD OR CC0-1.0

;; Runs the procedures of old.scm and new.scm on text outside ASCII and
;; exits with 1 if a procedure of new.scm gives a wrong result.  Run it as
;; guile check.scm DIRECTORY.

(define directory (cadr (command-line)))
(load (string-append directory "/old.scm"))
(load (string-append directory "/new.scm"))

(define (truth x) (and x #t))

(define cases
  `(("placeholders" ,(lambda (t) (old-placeholders t #f))
     ,(lambda (t) (placeholders t #f))
     ("Tajpu nomon por serĉi inter la {category}." ("{category}"))
     ("输入名称来搜索{category}。" ("{category}"))
     ("{a} ĉ {b} ĉĉ {c}" ("{a}" "{b}" "{c}")))
    ("escape" ,old-escape-ampersands ,escape-ampersands
     ("Bréval & Kreutzer &amp; ĉ &#233;" "Bréval &amp; Kreutzer &amp; ĉ &#233;"))
    ("scheme" ,(compose truth old-scheme?) ,(compose truth scheme?)
     ("https://de.wikipedia.org/wiki/Bréval" #t)
     ("é.html" #f))
    ("piece-id" ,old-piece-id ,piece-id
     ("http://ĉ.org/cgibin/piece-info.cgi?id=123" 123))))

(define wrong
  (apply +
         (map (lambda (case)
                (let ((name (car case)) (old (cadr case)) (new (caddr case)))
                  (apply +
                         (map (lambda (example)
                                (let* ((text (car example))
                                       (expected (cadr example))
                                       (o (catch #t (lambda () (old text))
                                            (lambda args (list 'error args))))
                                       (n (new text)))
                                  (format #t "~a ~s~%  old ~a ~s~%  new ~a ~s~%"
                                          name text
                                          (if (equal? o expected) "ok" "WRONG") o
                                          (if (equal? n expected) "ok" "WRONG") n)
                                  (if (equal? n expected) 0 1)))
                              (cdddr case)))))
              cases)))

(format #t "wrong results of new.scm: ~a~%" wrong)
(exit (if (zero? wrong) 0 1))
