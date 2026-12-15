\key re \minor
\time 2/2
\partial 4
s4
s1*8
\set Score.measureLength = #3/4
\set Score.repeatCommands = #`((volta ,#{ \markup \volta-number "1." #}))
s2.
\bar ":|."
\set Score.repeatCommands = #`((volta #f) (volta ,#{ \markup \volta-number "2." #}))
\time 3/4
s2.
\set Score.repeatCommands = #'((volta #f))
s2.*6
\time 2/2
s1*8
\set Score.repeatCommands = #`((volta ,#{ \markup \volta-number "1." #}))
s1
\bar ":|."
\set Score.measureLength = #3/4
\set Score.repeatCommands = #`((volta #f) (volta ,#{ \markup \volta-number "2." #}))
s2.
\set Score.repeatCommands = #'((volta #f))
