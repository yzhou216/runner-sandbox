% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

\version "2.26.0"
\paper { page-breaking = #ly:page-turn-breaking }
\markup "First"
\noPageBreak
\score { \new Staff \repeat unfold 8 { c'4 d' e' f' | } }
\markup "Second"
\noPageBreak
\score { \new Staff \repeat unfold 8 { c'4 d' e' f' | } }
