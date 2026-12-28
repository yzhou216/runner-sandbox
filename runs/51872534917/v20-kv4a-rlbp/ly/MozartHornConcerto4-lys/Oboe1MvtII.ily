\version "2.26.0"

oboeOneMvtII = \relative c''
{
  \key bes \major
  R2.*10 |

  %N
  f2. |
  \tuplet 3/2 {g8( a bes)} bes4~ bes16( a g f) |
  \tuplet 3/2 {ees8( f g)} g4~ g16( f ees d) |
  f8( ees d4) r |
  R2.*2 |
  f2. |
  ees2 d4 |
  c' bes a |
  bes bes, r |

  %O
  R2.*25 |
  \override DynamicTextSpanner.style = #'none
  \crescTextCresc
  r4 f'\< f |
  c8.\f d16 ees4( d) |
  c8. d16 ees4( d8) bes'~ |
  bes( g f d ees c) |

  %P
  bes4 r r |
  R2.*4 |
  bes'2.~\p |
  bes |
  a~ |
  a4( bes) r |
  R2.*19 |

  %Q
  R2.*7 |
  a2.( |
  bes4) f( ees |
  d f ees) |
  d bes'\pp bes |
  bes r r |
}
