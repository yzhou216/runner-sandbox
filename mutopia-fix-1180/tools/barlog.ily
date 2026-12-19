% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

% Logs, for each grob with an input location, the bar number, the
% measure position, the location, and the grob name to stderr as
% BAR<TAB>bar<TAB>position<TAB>file:line:char:column<TAB>grob.  Use with
% -dinclude-settings=barlog.ily and the catalog directory of the tooling on
% the include path.
\include "composers.ily"
\layout {
  \context {
    \Score
    \consists
    #(lambda (context)
       (make-engraver
        (acknowledgers
         ((grob-interface engraver grob source-engraver)
          (let* ((cause (ly:grob-property grob 'cause))
                 (loc (and (ly:stream-event? cause) (ly:event-property cause 'origin))))
            (if (ly:input-location? loc)
                (let ((fl (ly:input-file-line-char-column loc)))
                  (format (current-error-port) "BAR\t~a\t~a\t~a:~a:~a\t~a\n"
                          (ly:context-property context 'currentBarNumber)
                          (ly:context-property context 'measurePosition)
                          (car fl) (cadr fl) (caddr fl) (grob::name grob)))))))))
  }
}
