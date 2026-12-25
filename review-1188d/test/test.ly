% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0
% Smoke test of rv-color.ily and scan.py, with known contacts
\version "2.26.0"
\paper { #(set-paper-size "a4") }
inc = \markup \score {
  \new Staff { \clef alto \key d \major s8 }
  \layout { indent = 0 line-width = 15\mm ragged-right = ##f \context { \Staff \remove "Time_signature_engraver" } }
}
\score {
  \new StaffGroup <<
    \new Staff \with { instrumentName = \inc } \relative c'' {
      \once \override TextScript.extra-offset = #'(0 . -3)
      c4^"Touch" <c d>8[ e] f4( g) |
      c,,4~ c c'( e |
      << { \voiceOne g'4 a b c } \new Voice { \voiceTwo a,4 b c d } >> \oneVoice |
      c4 r2. \bar "|."
    }
    \new Staff \relative c { \clef "treble_8" c4 d e f | g a b c | d e f g | c,1 }
    \new Lyrics \lyricmode { la la la la la la la la la la la la la }
  >>
  \layout { }
  \midi { }
}
