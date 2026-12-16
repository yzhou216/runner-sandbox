% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0
%
% Bars 26 and 27 of the right hand of La Majestueuse
% (RoyerJNP/PremierLivre, LaMajestueuse/score.ily, lines 59 and 60),
% variant appoggiatura, with a left hand that strikes each downbeat.
\version "2.26.0"
\language "italiano"
\score {
  <<
    \new Staff {
      \time 3/4
      la''2 r16 sol''32*6/9 fa'' sol'' la'' sol'' fa'' mi'' re'' do'' |
      \appoggiatura do''8 sib'8. la'16 \appoggiatura la'8 sib'4. do''8 |
      re''2. |
    }
    \new Staff { \clef bass \time 3/4 fa2. | sol2. | la2. | }
  >>
  \midi { }
}
