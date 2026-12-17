% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

% Spacing defaults of LilyPond that the gaps of gaps.py assume
\version "2.26.0"

#(define (show name value) (format #t "~a: ~s~%" name value))
#(show 'default-staff-staff-spacing
   (assoc-get 'default-staff-staff-spacing
     (assoc-get 'VerticalAxisGroup all-grob-descriptions)))
#(for-each
  (lambda (name) (show name (ly:output-def-lookup $defaultpaper name)))
  '(system-system-spacing score-system-spacing markup-system-spacing
    ragged-bottom ragged-last-bottom))
