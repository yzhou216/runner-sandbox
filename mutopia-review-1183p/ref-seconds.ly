% Reference: stemless whole-note seconds, one case per staff
\score {
  <<
    \new Staff { <c'' d''>1 }
    \new Staff << { d''1 } \\ { c''1 } >>
    \new Staff { \partcombine { d''1 ~ d''1 } { c''1 ~ c''1 } }
    \new Staff { \partcombine { d''1 } { c''1 } }
  >>
  \layout { }
}
