\version "2.26.0"

\include "defs.ily"

\paper
{
  ragged-last-bottom = ##f
}

\book
{
  \include "header.ily"
  \score
  {
    \new Staff
    {
      \accidentalStyle modern
      \set Score.skipBars = ##t
      << \mvtI \outlineMvtI >>
    }
  }
  \score
  {
    \new Staff
    {
      \accidentalStyle modern
      \set Score.skipBars = ##t
      << \mvtII \outlineMvtII >>
    }
  }
  \score
  {
    \new Staff
    {
      \accidentalStyle modern
      \set Score.skipBars = ##t
      << \mvtIII \outlineMvtIII >>
    }
  }
}
