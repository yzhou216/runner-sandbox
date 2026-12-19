% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0
%
% Settings that LilyPond includes before a score with -dinclude-settings.
% A Score engraver records the end of the last note, rest, or lyric of the
% score, the end of the last skip, and the last time step, and prints them
% as a REVIEW-END line, with the source location of the event that ends
% last, so that a spacer voice that runs past the music shows.  At the end
% of the first score it also prints a REVIEW-VAR line with the length in
% whole notes of each music variable of the file, so that a dynamics or
% spacer variable can be compared with the music it goes with.

#(define review-module (current-module))
#(define review-vars-done #f)
#(define review-builtin (make-hash-table))
#(module-for-each (lambda (sym var) (hashq-set! review-builtin sym #t)) review-module)

#(define (review-end-engraver context)
   (let ((music-end 0) (music-loc #f) (skip-end 0) (skip-loc #f) (last-now 0))
     (define (location event)
       (let ((origin (ly:event-property event 'origin #f)))
         (if (ly:input-location? origin)
             (let ((l (ly:input-file-line-char-column origin)))
               (format #f "~a:~a" (basename (car l)) (cadr l)))
             "?")))
     (define (heard event)
       (let* ((now (ly:context-current-moment context))
              (main (ly:moment-main now))
              (dur (ly:event-property event 'duration #f))
              (len (if (and (ly:duration? dur) (zero? (ly:moment-grace now)))
                       (ly:duration->number dur)
                       0))
              (end (+ main len)))
         (if (ly:in-event-class? event 'skip-event)
             (if (>= end skip-end) (begin (set! skip-end end) (set! skip-loc (location event))))
             (if (>= end music-end) (begin (set! music-end end) (set! music-loc (location event)))))))
     (make-engraver
      ((initialize engraver)
       (ly:add-listener heard (ly:context-events-below context) 'rhythmic-event))
      ((start-translation-timestep engraver)
       (let ((main (ly:moment-main (ly:context-current-moment context))))
         (if (> main last-now) (set! last-now main))))
      ((finalize engraver)
       (ly:message "REVIEW-END ~a music-end=~a (~a) skip-end=~a (~a) last-step=~a"
                   (if (> (max skip-end last-now) music-end) "PAST" "ok")
                   music-end music-loc skip-end skip-loc last-now)
       (if (not review-vars-done)
           (begin
             (set! review-vars-done #t)
             (for-each
              (lambda (entry) (ly:message "REVIEW-VAR ~a ~a" (car entry) (cdr entry)))
              (sort
               (filter identity
                       (module-map
                        (lambda (sym var)
                          (let ((value (and (variable-bound? var) (variable-ref var))))
                            (and (ly:music? value)
                                 (not (hashq-ref review-builtin sym))
                                 (cons sym (ly:moment-main (ly:music-length value))))))
                        review-module))
               (lambda (a b) (string<? (symbol->string (car a)) (symbol->string (car b))))))))))))

\layout {
  \context {
    \Score
    \consists #review-end-engraver
  }
}
