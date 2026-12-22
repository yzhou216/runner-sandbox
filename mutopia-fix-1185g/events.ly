% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

% Dump of the dynamics, hairpins, text scripts, and rehearsal marks of a
% score, for lilypond -dinclude-settings=events.ly.  Each line on standard
% output gives the bar number, the position in the bar, the voice, the
% notes that start in the voice at that moment, and the events:
%
%   EV BAR POS VOICE NOTES EVENTS

#(define (ev-describe ev)
   (let* ((m (ly:event-property ev 'music-cause))
          (name (and (ly:music? m) (ly:music-property m 'name)))
          (paren (ly:event-property ev 'parenthesize #f))
          (paren2 (and (ly:music? m) (ly:music-property m 'parenthesize #f)))
          (dir (ly:event-property ev 'direction #f))
          (text (ly:event-property ev 'text #f))
          (span (ly:event-property ev 'span-direction #f))
          (stype (ly:event-property ev 'span-type #f))
          (tweaks (ly:event-property ev 'tweaks '())))
     (string-append
      (symbol->string (or name 'unknown))
      (if span (format #f "/~a" (if (= span START) "start" "stop")) "")
      (if text (format #f "[~a]" (if (markup? text) (markup->string text) text)) "")
      (if (or paren paren2) "(paren)" "")
      (if stype (format #f "<~a>" stype) "")
      (if (pair? tweaks) (format #f "~a" tweaks) "")
      (if dir (format #f "{dir ~a}" dir) ""))))

#(define (ev-dump-engraver context)
   (let ((notes '())
         (events '()))
     (make-engraver
      (listeners
       ((note-event engraver ev)
        (set! notes (cons (string-append
                           (let ((s (format #f "~a" (ly:event-property ev 'pitch))))
                             (substring s 8 (- (string-length s) 2)))
                           (ly:duration->string (ly:event-property ev 'duration)))
                          notes)))
       ((absolute-dynamic-event engraver ev)
        (set! events (cons (ev-describe ev) events)))
       ((span-dynamic-event engraver ev)
        (set! events (cons (ev-describe ev) events)))
       ((break-span-event engraver ev)
        (set! events (cons (ev-describe ev) events)))
       ((articulation-event engraver ev)
        (set! events (cons (string-append "art:" (format #f "~a" (ly:event-property ev (quote articulation-type)))) events)))
       ((trill-span-event engraver ev)
        (set! events (cons (ev-describe ev) events)))
       ((text-script-event engraver ev)
        (set! events (cons (ev-describe ev) events))))
      ((stop-translation-timestep engraver)
       (if (pair? events)
           (format #t "EV ~a ~a ~a ~a ~a\n"
                   (ly:context-property context 'currentBarNumber)
                   (let ((pos (ly:context-property context 'measurePosition)))
                     (if (ly:moment? pos)
                         (format #f "~a~a"
                                 (ly:moment-main pos)
                                 (if (zero? (ly:moment-grace pos)) ""
                                     (format #f "g~a" (ly:moment-grace pos))))
                         "?"))
                   (ly:context-id context)
                   (reverse notes)
                   (reverse events)))
       (set! notes '())
       (set! events '())))))

#(define (ev-mark-engraver context)
   (let ((marks '()))
     (make-engraver
      (listeners
       ((ad-hoc-mark-event engraver ev)
        (set! marks (cons (ev-describe ev) marks)))
       ((rehearsal-mark-event engraver ev)
        (set! marks (cons (ev-describe ev) marks))))
      ((stop-translation-timestep engraver)
       (if (pair? marks)
           (format #t "MK ~a ~a ~a\n"
                   (ly:context-property context 'currentBarNumber)
                   (ly:moment-main (ly:context-property context 'measurePosition))
                   (reverse marks)))
       (set! marks '())))))

\layout {
  \context {
    \Voice
    \consists #ev-dump-engraver
  }
  \context {
    \Score
    \consists #ev-mark-engraver
  }
}
