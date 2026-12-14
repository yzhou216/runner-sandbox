% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0
%
% Prints each beam on standard error as "BEAMDUMP" and the moments of its
% stems, for LilyPond 2.26 with -dinclude-settings.

#(define (beamdump-moment m)
   (if (ly:moment? m)
       (string-append
        (number->string (ly:moment-main m))
        (if (zero? (ly:moment-grace m))
            ""
            (string-append "g" (number->string (ly:moment-grace m)))))
       "?"))

#(define (beamdump beam)
   (let ((port (current-error-port)))
     (force-output port)
     (display
      (apply string-append
             "BEAMDUMP"
             (map (lambda (stem)
                    (string-append " " (beamdump-moment (grob::when stem))))
                  (ly:grob-array->list (ly:grob-object beam 'stems))))
      port)
     (newline port)
     (force-output port)))

\layout {
  \context {
    \Score
    \override Beam.before-line-breaking = #beamdump
  }
}
