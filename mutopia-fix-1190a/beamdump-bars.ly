% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0
%
% Prints each beam on standard error as "BEAMDUMP", the moments of its
% stems, "#", and the bar number of each stem, for LilyPond 2.26 with
% -dinclude-settings.

#(define (beamdump-moment m)
   (if (ly:moment? m)
       (string-append
        (number->string (ly:moment-main m))
        (if (zero? (ly:moment-grace m))
            ""
            (string-append "g" (number->string (ly:moment-grace m)))))
       "?"))

#(define (beamdump-bar stem)
   (let* ((col (ly:item-get-column stem))
          (loc (and col (ly:grob-property col 'rhythmic-location #f))))
     (if (pair? loc) (number->string (car loc)) "?")))

#(define (beamdump beam)
   (let ((port (current-error-port))
         (stems (ly:grob-array->list (ly:grob-object beam 'stems))))
     (force-output port)
     (display
      (apply string-append
             "BEAMDUMP"
             (append
              (map (lambda (stem) (string-append " " (beamdump-moment (grob::when stem)))) stems)
              (list " #")
              (map (lambda (stem) (string-append " " (beamdump-bar stem))) stems)))
      port)
     (newline port)
     (force-output port)))

\layout {
  \context {
    \Score
    \override Beam.before-line-breaking = #beamdump
  }
}
