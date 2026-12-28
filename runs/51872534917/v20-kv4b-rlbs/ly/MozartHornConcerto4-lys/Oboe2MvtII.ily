\version "2.26.0"

oboeTwoMvtII = \relative c''
{
  \key bes \major
  R2.*10 |

  %N
  d2. |
  \tuplet 3/2 {ees8( f g)} g4~ g16( f ees d) |
  \tuplet 3/2 {c8( d ees)} ees4~ ees16( d c bes) |
  d8( c bes4) r |
  R2.*2 |
  f2. |
  a2 bes4 |
  ees d ees |
  d bes r |

  %O
  R2.*25 |
  \override DynamicTextSpanner.style = #'none
  \crescTextCresc
  r4 f\< f |
  a8.\f bes16 c4( bes) |
  a8. bes16 c4( bes8) d |
  ees4 d8( bes c a) |

  %P
  bes4 r r |
  R2.*4 |
  d2.\p |
  ees~ |
  ees~ |
  ees4( d) r |
  R2.*19 |

  %Q
  R2.*7 |
  ees2.( |
  d4) d( c |
  bes d c) |
  bes d\pp d |
  d r r |
}
