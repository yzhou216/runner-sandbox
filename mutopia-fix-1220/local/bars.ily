% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0
%
% Prints the bar, the measure position, and the source of each music
% event of a Voice, for --define-default=include-settings=bars.ily

\layout {
  \context {
    \Voice
    \consists
    #(lambda (context)
       (make-engraver
        (listeners
         ((music-event engraver event)
          (let ((o (ly:event-property event 'origin)))
            (if (ly:input-location? o)
                (let ((l (ly:input-file-line-char-column o)))
                  (ly:message "EV ~a ~a ~a:~a:~a ~a"
                              (ly:context-property context 'currentBarNumber)
                              (ly:context-property context 'measurePosition)
                              (basename (car l)) (cadr l) (caddr l)
                              (ly:event-property event 'class)))))))))
  }
}
