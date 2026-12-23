;; -*- coding: utf-8 -*-
;; Procedures of site/haunt.scm of the Mutopia Project at e47a25fe0
;; (master), which use regular expressions

(use-modules (ice-9 regex))

(define (old-placeholders text format?)
  (sort (map match:substring
             (list-matches (if format?
                               "~.|\\{[A-Za-z0-9_]+\\}"
                               "\\{[A-Za-z0-9_]+\\}")
                           text))
        string<?))

(define (old-escape-ampersands text)
  (regexp-substitute/global
   #f "&([A-Za-z]+;|#[0-9]+;|#x[0-9A-Fa-f]+;)?" text
   'pre (lambda (m) (if (match:substring m 1) (match:substring m 0) "&amp;"))
   'post))

(define (old-scheme? address)
  (string-match "^[A-Za-z][A-Za-z0-9+.-]*:" address))

(define (old-piece-id href)
  (let ((m (string-match "piece-info\\.cgi\\?id=([0-9]+)$" href)))
    (and m (string->number (match:substring m 1)))))
