% homemade functions for the Max Reger
% violin sonatas:

% Function Definitions:

% To make a 'homemade' grace note:
cbSmaller = {
  \set fontSize = #-3
  \override Stem.length-fraction = #0.7
  \override Flag.stroke-style = #"grace"
  \override Beam.beam-thickness = #0.25
  \override Beam.length-fraction = #0.6
}

% To return to normal notes:
cbNormal = {
  \set fontSize = #1
  \revert Stem.length-fraction
  \revert Flag.stroke-style
  \revert Beam.beam-thickness
  \revert Beam.length-fraction
}

beamEight = {
  \set Score.beatBase = #1/8
  \set Score.beamMinimumSubdivision = #1/8
}

beamFour = {
  \set Score.beatBase = #1/4
  \set Score.beamMinimumSubdivision = #1/4
}

cbDivide = {
  \set subdivideBeams = ##t
  \set respectIncompleteBeams = ##t
}

cbNoDivide = {
  \set subdivideBeams = ##f
}

% Make a unique dynamic mark, the ffz:
ffz = #(make-dynamic-script "ffz")

% Add markup above the note and move it from the default placement:
cbMarkUp =
#(define-music-function (music text vert horiz) (ly:music? string? number? number?)
   #{
     \once \override TextScript.extra-offset = #(cons vert horiz)
     $music \markup { $text }
   #})
