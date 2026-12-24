%% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%%
%% SPDX-License-Identifier: 0BSD OR CC0-1.0
%%
%% Gives each grob a color of its own, 24-bit id, and writes to $SCAN_TABLE
%% one line per grob: G, id, grob name, 1 inside an incipit, origin of its
%% cause.  After line breaking, it writes P, id, id of X parent, id of Y
%% parent.  Loaded with --define-default=include-settings.

#(define scan-port
   (open-output-file (or (getenv "SCAN_TABLE") "scan-table.tsv")))
#(define scan-count 0)
#(define scan-incipit 0)
#(define scan-ids (make-weak-key-hash-table 100000))

#(define (scan-id grob)
   (and (ly:grob? grob)
        (or (hashq-ref scan-ids grob #f)
            (let ((orig (ly:grob-original grob)))
              (and (ly:grob? orig) (hashq-ref scan-ids orig #f)))
            0)))

#(define (scan-origin grob)
   (let loop ((cause (ly:grob-property grob 'cause)) (n 0))
     (cond ((> n 6) "")
           ((ly:stream-event? cause)
            (let ((origin (ly:event-property cause 'origin)))
              (if (ly:input-location? origin)
                  (let ((l (ly:input-file-line-char-column origin)))
                    (format #f "~a:~a:~a" (car l) (cadr l) (cadddr l)))
                  "")))
           ((ly:grob? cause) (loop (ly:grob-property cause 'cause) (1+ n)))
           (else ""))))

#(define (scan-engraver context)
   (make-engraver
    (acknowledgers
     ((grob-interface engraver grob source-engraver)
      (set! scan-count (1+ scan-count))
      (let* ((id scan-count)
             (r (logand (ash id -16) 255))
             (g (logand (ash id -8) 255))
             (b (logand id 255))
             (alb (ly:grob-property-data grob 'after-line-breaking)))
        (hashq-set! scan-ids grob id)
        (ly:grob-set-property! grob 'color
                               (list (/ r 255.0) (/ g 255.0) (/ b 255.0)))
        (ly:grob-set-property!
         grob 'after-line-breaking
         (lambda (gr)
           (format scan-port "P\t~a\t~a\t~a\n" (scan-id gr)
                   (scan-id (ly:grob-parent gr X))
                   (scan-id (ly:grob-parent gr Y)))
           (force-output scan-port)
           (if (procedure? alb) (alb gr) alb)))
        (format scan-port "G\t~a\t~a\t~a\t~a\n" id (grob::name grob)
                (if (> scan-incipit 0) 1 0) (scan-origin grob))
        (force-output scan-port))))))

%% Grobs that LilyPond engraves while it prints a system start text, as
%% the incipits of an edition do, are marked as incipit grobs
#(let ((print system-start-text::print))
   (module-set! (resolve-module '(lily)) 'system-start-text::print
                (lambda (grob)
                  (set! scan-incipit (1+ scan-incipit))
                  (let ((s (print grob)))
                    (set! scan-incipit (1- scan-incipit))
                    s))))

#(add-hook! exit-hook (lambda args (force-output scan-port)))

\layout {
  \context {
    \Score
    \consists #scan-engraver
  }
}
