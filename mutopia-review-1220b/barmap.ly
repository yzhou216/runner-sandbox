% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

% Settings file for lilypond -dinclude-settings: logs the bar number and
% the measure position of each note head and rest with the file, line, and
% character of its source, so that contacts found by their point-and-click
% links can be given bar numbers.
#(define (barmap-log context grob)
   (let* ((cause (ly:grob-property grob 'cause))
          (loc (and (ly:stream-event? cause) (ly:event-property cause 'origin))))
     (if (ly:input-location? loc)
         (let ((l (ly:input-file-line-char-column loc)))
           (ly:message "BARMAP\t~a:~a:~a\t~a\t~a"
                       (car l) (cadr l) (caddr l)
                       (ly:context-property context 'currentBarNumber)
                       (ly:moment-main (ly:context-property context 'measurePosition)))))))

#(define (barmap-engraver context)
   (make-engraver
    (acknowledgers
     ((note-head-interface engraver grob source-engraver)
      (barmap-log context grob))
     ((rest-interface engraver grob source-engraver)
      (barmap-log context grob)))))

\layout {
  \context {
    \Voice
    \consists #barmap-engraver
  }
}
