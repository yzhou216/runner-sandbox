% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

% Text scripts without an override
\version "2.16.1"
\header { tagline = ##f }
\score {
  \new Staff { c''4^\markup { a tempo } d''^"con forza" e'' f'' }
  \layout { }
}
