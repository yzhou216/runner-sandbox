% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

%% Attribution engraver: writes, for each grob of the kinds below whose
%% cause leads to an event with an origin, the name of the grob, the
%% origin of its event, and the bar number, to $LINKS_OUT/links-PID.tsv.
%% It also sets the cause of each accidental to the event of its note,
%% which LilyPond reads only for point-and-click links, so that an
%% engraving with -dpoint-and-click links each accidental to its note.
#(define attr-port #f)
#(define (attr-out)
   (if (not attr-port)
       (set! attr-port
             (open-file (format #f "~a/links-~a.tsv"
                                (or (getenv "LINKS_OUT") ".") (getpid))
                        "a")))
   attr-port)
#(define attr-names
   '(NoteHead Tie Slur PhrasingSlur LaissezVibrerTie RepeatTie
     Accidental AccidentalCautionary Beam Script TextScript Fingering
     StringNumber StrokeFinger DynamicText Hairpin TupletNumber
     TupletBracket BreathingSign TextSpanner TrillSpanner RehearsalMark
     MetronomeMark LyricText MultiMeasureRestText SustainPedal Arpeggio
     Glissando))
#(define (Attr_engraver context)
   (make-engraver
    (acknowledgers
     ((grob-interface engraver grob source-engraver)
      (let ((name (grob::name grob))
            (cause (event-cause grob)))
        (if (and (memq name attr-names)
                 (ly:stream-event? cause)
                 (ly:input-location? (ly:event-property cause 'origin)))
            (let ((loc (ly:input-file-line-char-column
                        (ly:event-property cause 'origin))))
              (if (memq name '(Accidental AccidentalCautionary))
                  (ly:grob-set-property! grob 'cause cause))
              (format (attr-out) "~a\t~a\t~a\t~a\t~a\t~a\t~a\n"
                      name (car loc) (cadr loc) (caddr loc) (cadddr loc)
                      (ly:context-property context 'currentBarNumber)
                      (ly:moment-main (ly:context-property context 'measurePosition))))))))))
\layout { \context { \Score \consists #Attr_engraver } }
