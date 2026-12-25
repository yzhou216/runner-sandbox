%% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%%
%% SPDX-License-Identifier: 0BSD OR CC0-1.0

%% Copy of the lilypond skill's scripts/dump-events.ily, with a duration
%% guard for events without one.

%% Print every musical event of a score as a tab-separated line on
%% standard output, without touching the score file.  events.rs loads this
%% with --define-default=include-settings and reads the lines; to use it
%% alone, run
%%
%%   lilypond --define-default=include-settings=/abs/path/dump-events.ily \
%%            --define-default=no-print-pages FILE.ly > events.txt
%%
%% Each line is
%%
%%   EV  bar  position  grace  staff  voice  kind  a  b  c
%%
%% where position is the place in the bar as a fraction of a whole note,
%% grace is the grace-note offset (0 outside grace notes), staff and voice
%% are context ids (or a numbered context name when the id is empty), and
%% a, b, c depend on the kind: a note gives its LilyPond pitch, scientific
%% pitch, and duration; a rest its duration; a lyric its text; spanners
%% (slur, phrasing-slur, cresc, decresc, beam, trill, sustain) give start
%% or stop.  Only typeset scores are dumped: a score with only \midi has
%% no engravers.

\version "2.24.0"

#(define dump-names '())

#(define (dump-name ctx)
   (let ((id (ly:context-id ctx)))
     ;; Implicitly created contexts have the id \new
     (if (and (string? id) (not (string-null? id)) (not (string=? id "\\new")))
         id
         (let ((known (assq ctx dump-names)))
           (if known
               (cdr known)
               (let ((name (format #f "~a~a" (ly:context-name ctx)
                                   (1+ (length dump-names)))))
                 (set! dump-names (acons ctx name dump-names))
                 name))))))

#(define (dump-staff ctx)
   (dump-name (or (ly:context-find ctx 'Staff) ctx)))

#(define (dump-pitch p)
   (let* ((n (ly:pitch-notename p))
          (alt (ly:pitch-alteration p))
          (flat-s (memv n '(2 5)))
          (acc (cond ((= alt 0) "")
                     ((= alt 1/2) "is")
                     ((= alt 1) "isis")
                     ((= alt -1/2) (if flat-s "s" "es"))
                     ((= alt -1) (if flat-s "ses" "eses"))
                     ((= alt 1/4) "ih")
                     ((= alt -1/4) "eh")
                     ((= alt 3/4) "isih")
                     ((= alt -3/4) "eseh")
                     (else (format #f "[~a]" alt))))
          (oct (1+ (ly:pitch-octave p))))
     (string-append
      (vector-ref #("c" "d" "e" "f" "g" "a" "b") n)
      acc
      (cond ((> oct 0) (make-string oct #\'))
            ((< oct 0) (make-string (- oct) #\,))
            (else "")))))

#(define (dump-scientific p)
   (let ((alt (ly:pitch-alteration p)))
     (string-append
      (vector-ref #("C" "D" "E" "F" "G" "A" "B") (ly:pitch-notename p))
      (cond ((= alt 0) "")
            ((= alt 1/2) "#")
            ((= alt 1) "x")
            ((= alt -1/2) "b")
            ((= alt -1) "bb")
            (else (format #f "[~a]" alt)))
      (number->string (+ 4 (ly:pitch-octave p))))))

#(define (dump-text x)
   (cond ((string? x) x)
         ((markup? x) (markup->string x))
         ((symbol? x) (symbol->string x))
         ((not x) "")
         (else (format #f "~a" x))))

#(define (dump-span event)
   (let ((d (ly:event-property event 'span-direction)))
     (cond ((eqv? d -1) "start") ((eqv? d 1) "stop") (else "?"))))

%% An upbeat at the start counts as bar 0, as in scripts/midi-notes.rs:
%% its measurePosition is negative, and the first bar line comes within
%% one measure of the start.  A \partial later in the piece is left alone.
#(define (dump-bar ctx pos now)
   (let* ((bar (ly:context-property ctx 'currentBarNumber))
          (len (ly:context-property ctx 'measureLength))
          ;; measureLength is a moment before 2.25 and a number after
          (len (if (ly:moment? len) (ly:moment-main len) len)))
     (if (and (ly:moment? pos) (number? len)
              (negative? (ly:moment-main pos))
              (<= (- (ly:moment-main now) (ly:moment-main pos)) len))
         (- bar 1)
         bar)))

#(define (dump-line-now ctx kind a b c)
   (let* ((pos (ly:context-property ctx 'measurePosition))
          (now (ly:context-current-moment ctx))
          (bar (dump-bar ctx pos now)))
     (format #t "EV\t~a\t~a\t~a\t~a\t~a\t~a\t~a\t~a\t~a\n"
             bar
             (if (ly:moment? pos) (ly:moment-main pos) "?")
             (ly:moment-grace now)
             (dump-staff ctx)
             (dump-name ctx)
             kind a b c)))

%% Events are printed in process-music, after every event of the time
%% step has been heard.  Printed from the listeners, the first notes of a
%% voice that is iterated before the \partial would land at position 0 of
%% bar 1.
#(define (dump-engraver context)
   (define pending '())
   (define (dump-line ctx kind a b c)
     (set! pending (cons (list ctx kind a b c) pending)))
   (make-engraver
    ((process-music engraver)
     (for-each (lambda (args) (apply dump-line-now args)) (reverse pending))
     (set! pending '()))
    (listeners
     ((note-event engraver event)
      (let ((p (ly:event-property event 'pitch))
            (d (ly:event-property event 'duration)))
        (dump-line context "note"
                   (if (ly:pitch? p) (dump-pitch p) "?")
                   (if (ly:pitch? p) (dump-scientific p) "?")
                   (if (ly:duration? d) (ly:duration->string d) "?"))))
     ((rest-event engraver event)
      (dump-line context "rest" ""  ""
                 (let ((d (ly:event-property event 'duration))) (if (ly:duration? d) (ly:duration->string d) "?"))))
     ((multi-measure-rest-event engraver event)
      (dump-line context "mmrest" "" ""
                 (let ((d (ly:event-property event 'duration))) (if (ly:duration? d) (ly:duration->string d) "?"))))
     ((lyric-event engraver event)
      (dump-line context "lyric" (dump-text (ly:event-property event 'text)) ""
                 (let ((d (ly:event-property event 'duration)))
                   (if (ly:duration? d) (ly:duration->string d) ""))))
     ((hyphen-event engraver event)
      (dump-line context "hyphen" "" "" ""))
     ((extender-event engraver event)
      (dump-line context "extender" "" "" ""))
     ((absolute-dynamic-event engraver event)
      (dump-line context "dynamic" (dump-text (ly:event-property event 'text)) "" ""))
     ((crescendo-event engraver event)
      (dump-line context "cresc" (dump-span event)
                 (dump-text (ly:event-property event 'span-type)) ""))
     ((decrescendo-event engraver event)
      (dump-line context "decresc" (dump-span event)
                 (dump-text (ly:event-property event 'span-type)) ""))
     ((slur-event engraver event)
      (dump-line context "slur" (dump-span event) "" ""))
     ((phrasing-slur-event engraver event)
      (dump-line context "phrasing-slur" (dump-span event) "" ""))
     ((tie-event engraver event)
      (dump-line context "tie" "" "" ""))
     ((beam-event engraver event)
      (dump-line context "beam" (dump-span event) "" ""))
     ((articulation-event engraver event)
      (dump-line context "articulation"
                 (dump-text (ly:event-property event 'articulation-type))
                 (dump-text (ly:event-property event 'direction)) ""))
     ((text-script-event engraver event)
      (dump-line context "text" (dump-text (ly:event-property event 'text))
                 (dump-text (ly:event-property event 'direction)) ""))
     ((tempo-change-event engraver event)
      (dump-line context "tempo" (dump-text (ly:event-property event 'text))
                 (let ((u (ly:event-property event 'tempo-unit)))
                   (if (ly:duration? u) (ly:duration->string u) ""))
                 (dump-text (ly:event-property event 'metronome-count))))
     ((key-change-event engraver event)
      (let ((t (ly:event-property event 'tonic)))
        (dump-line context "key" (if (ly:pitch? t) (dump-pitch t) "")
                   "" "")))
     ((trill-span-event engraver event)
      (dump-line context "trill" (dump-span event) "" ""))
     ((sustain-event engraver event)
      (dump-line context "sustain" (dump-span event) "" ""))
     ((break-event engraver event)
      (dump-line context "break"
                 (dump-text (ly:event-property event 'break-permission)) "" "")))))

\layout {
  \context { \Voice \consists #dump-engraver }
  \context { \CueVoice \consists #dump-engraver }
  \context { \Lyrics \consists #dump-engraver }
  \context { \Dynamics \consists #dump-engraver }
}
