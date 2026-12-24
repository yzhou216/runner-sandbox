% SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
%
% SPDX-License-Identifier: 0BSD OR CC0-1.0

% Settings for -dinclude-settings: a colour for each kind of object that
% the measurement tells apart.  Colours do not change the layout.
\layout {
  \context {
    \Score
    \override Tie.color = #(rgb-color 0.8 0 0)
    \override RepeatTie.color = #(rgb-color 0.8 0 0)
    \override LaissezVibrerTie.color = #(rgb-color 0.8 0 0)
    \override Slur.color = #(rgb-color 0 0.6 0)
    \override PhrasingSlur.color = #(rgb-color 0 0.6 0.6)
    \override Fingering.color = #(rgb-color 0 0 0.8)
    \override StringNumber.color = #(rgb-color 0.6 0 0.8)
    \override TupletNumber.color = #(rgb-color 0.8 0.4 0)
  }
}
