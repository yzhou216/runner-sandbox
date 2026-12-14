% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0
%
% Prints each beam on standard error as "BEAMDUMP" and the moments of its
% stems, for LilyPond 2.8 to 2.12.  An entry includes it after \version.

#(define (beamdump-moment m)
   (if (ly:moment? m)
       (string-append
        (number->string (ly:moment-main-numerator m)) "/"
        (number->string (ly:moment-main-denominator m))
        (if (or (not (defined? 'ly:moment-grace-numerator))
                (= 0 (ly:moment-grace-numerator m)))
            ""
            (string-append "g" (number->string (ly:moment-grace-numerator m))
                           "/" (number->string (ly:moment-grace-denominator m)))))
       "?"))

#(define (beamdump-column g)
   (cond ((not (ly:grob? g)) #f)
         ((memq 'paper-column-interface (ly:grob-interfaces g)) g)
         (else (beamdump-column (ly:grob-parent g 0)))))

#(define (beamdump-stems beam)
   (let ((s (ly:grob-object beam 'stems)))
     (cond ((list? s) s)
           ((defined? 'ly:grob-array->list) (ly:grob-array->list s))
           ((defined? 'ly:grob-array-length)
            (let loop ((i (1- (ly:grob-array-length s))) (acc '()))
              (if (< i 0)
                  acc
                  (loop (1- i) (cons (ly:grob-array-ref s i) acc)))))
           ((list? (ly:grob-property beam 'stems)) (ly:grob-property beam 'stems))
           (else '()))))

#(define (beamdump beam)
   (let ((port (current-error-port)))
     (force-output port)
     (display
      (apply string-append
             "BEAMDUMP"
             (map (lambda (stem)
                    (let ((col (beamdump-column stem)))
                      (string-append
                       " "
                       (beamdump-moment (and col (ly:grob-property col 'when))))))
                  (beamdump-stems beam)))
      port)
     (newline port)
     (force-output port)))

\layout {
  \context {
    \Score
    \override Beam #'before-line-breaking = #beamdump
  }
}
