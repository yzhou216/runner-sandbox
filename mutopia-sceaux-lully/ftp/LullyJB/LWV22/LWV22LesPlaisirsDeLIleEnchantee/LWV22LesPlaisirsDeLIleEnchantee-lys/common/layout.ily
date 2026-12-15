%%% layout.ily
%%%
%%% Author: Nicolas Sceaux <nicolas.sceaux@free.fr>
%%%

\paper {
  %% Page breaking
  #(define page-breaking ly:minimal-breaking)
  page-limit-inter-system-space = ##t
  page-limit-inter-system-space-factor = 1.4

  %% Margins, line width
  page-top-space = #(* 5 mm)
  left-margin = 12\mm
  right-margin = 12\mm
  #(define line-width (- paper-width (* 24 mm)))

  ragged-bottom = ##f
  ragged-last-bottom = ##f

  obsolete-between-system-space = 10 \mm  system-system-spacing.basic-distance = #(/ obsolete-between-system-space staff-space)  score-system-spacing.basic-distance = #(/ obsolete-between-system-space staff-space)
  obsolete-after-title-space = 5 \mm  markup-system-spacing.basic-distance = #(/ obsolete-after-title-space staff-space)
  obsolete-before-title-space = 10 \mm  score-markup-spacing.basic-distance = #(/ obsolete-before-title-space staff-space)
  obsolete-between-title-space = 2 \mm  markup-markup-spacing.basic-distance = #(/ obsolete-between-title-space staff-space)
  obsolete-between-system-padding = 4 \mm  system-system-spacing.padding = #(/ obsolete-between-system-padding staff-space)  score-system-spacing.padding = #(/ obsolete-between-system-padding staff-space)

}

\layout {
  #(define (compute-indent amount)
     (let ((indent (* amount mm)))
       (if (or (eqv? #t (ly:get-option 'ancient-style))
               (eqv? #t (ly:get-option 'non-incipit)))
           (begin ;(format #t "~% indent: ~a" indent)
             indent)
           (+ indent (* incipit-width mm)))))

  smallindent = #(compute-indent 10)
  noindent = #(compute-indent 0)
  largeindent = #(compute-indent 25)
  indent = \smallindent

  \context {
    \Score
    \name Score
    \override BarNumber.padding = #2
    \override InstrumentName.space-alist = #'((left-edge extra-space . 2.0))
    \accepts "StaffGroupNoBar"
    skipBars = ##t
  }
  \context {
    \StaffGroup
    \name StaffGroupNoBar
    \description "Like StaffGroup, but without spanbar"
    \remove "Span_bar_engraver"
    \accepts "StaffGroupNoBracket"
    \accepts "StaffGroup"
    \accepts "ChoirStaff"
  }
  \context {
    \StaffGroup
    \name StaffGroupNoBracket
    \description "Like StaffGroup, but without brackets"
    \remove "System_start_delimiter_engraver"
  }
  \context {
    \ChoirStaff
    \consists "Instrument_name_engraver"
  }
  \context {
    \Staff
    \name Staff
    \override VerticalAxisGroup.minimum-Y-extent = #'(-4 . 4)
    %% Figured bass
    figuredBassAlterationDirection = #RIGHT
    \override BassFigureAlignment.stacking-dir = #UP
    \override BassFigureAlignmentPositioning.direction = #DOWN
  }
  RemoveEmptyStaffContext = \context {
    \Staff
    \override Beam.auto-knee-gap = #'()
    \override VerticalAxisGroup.remove-empty = ##t
    \override VerticalAxisGroup.minimum-Y-extent = #'(-4 . 4)
  }
  \context {
    \Staff
    \name SmallStaff
    \description "Staff with small notes"
    fontSize = #-2
    \override StaffSymbol.staff-space = #(magstep -2)
  }
}

%% Custom staff groups in MIDI output
\midi {
  \context {
    \Score
    \accepts "StaffGroupNoBar"
  }
  \context {
    \StaffGroup
    \name StaffGroupNoBar
    \accepts "StaffGroupNoBracket"
    \accepts "StaffGroup"
    \accepts "ChoirStaff"
  }
  \context {
    \StaffGroup
    \name StaffGroupNoBracket
  }
}
