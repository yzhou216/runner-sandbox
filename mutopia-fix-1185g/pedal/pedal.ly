% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0
%
% Toe and heel marks of the pedal with each direction: below (_), above
% (^), neutral (-), and none, in this order in each bar.  The syntax is
% that of LilyPond 2.10, which LilyPond 2.26 also reads.
\version "2.10.0"
\header { tagline = ##f }
\score {
  \new Staff {
    \clef bass
    c4_\rtoe c^\rtoe c-\rtoe c\rtoe |
    c4_\ltoe c^\ltoe c-\ltoe c\ltoe |
    c4_\rheel c^\rheel c-\rheel c\rheel |
    c4_\lheel c^\lheel c-\lheel c\lheel |
  }
  \layout { }
}
