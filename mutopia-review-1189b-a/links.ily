% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

%% Links engraver: writes, for each note head, tie, slur, and phrasing
%% slur, the origin of its event and the bar number, to
%% $LINKS_OUT/links-PID.tsv
#(define links-port #f)
#(define (links-out)
   (if (not links-port)
       (set! links-port
             (open-file (format #f "~a/links-~a.tsv"
                                (or (getenv "LINKS_OUT") ".") (getpid))
                        "a")))
   links-port)
#(define (Links_engraver context)
   (make-engraver
    (acknowledgers
     ((grob-interface engraver grob source-engraver)
      (let ((name (grob::name grob))
            (cause (ly:grob-property grob 'cause)))
        (if (and (memq name '(NoteHead Tie Slur PhrasingSlur LaissezVibrerTie RepeatTie))
                 (ly:stream-event? cause)
                 (ly:input-location? (ly:event-property cause 'origin)))
            (let ((loc (ly:input-file-line-char-column
                        (ly:event-property cause 'origin))))
              (format (links-out) "~a\t~a\t~a\t~a\t~a\t~a\t~a\n"
                      name (car loc) (cadr loc) (caddr loc) (cadddr loc)
                      (ly:context-property context 'currentBarNumber)
                      (ly:moment-main (ly:context-property context 'measurePosition))))))))))
\layout { \context { \Score \consists #Links_engraver } }
