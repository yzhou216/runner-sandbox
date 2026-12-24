\version "2.26.0"
% Default G_8 clef; a forced text collision; two voices; a flag next to a head
\score {
  <<
    \new Staff { \clef "G_8" c'4 d' e'8 f' g'16 a' b' c'' | c'1 }
    \new Staff { \clef "treble" c''4 \once \override TextScript.extra-offset = #'(0 . -3) c''4^\markup XXXX << { c''8 d'' } \\ { a'4 } >> e''4 | g'8 a' b' c'' d'' e'' f'' g'' }
  >>
  \layout { }
}
