\version "2.26.0"

\score
{
  \new Staff
  {
    << \allegro \outlineAllegro >>
  }
}

\score
{
  \new Staff
  {
    \set Staff.instrumentName = "Romanze"
    << \romanze \outlineRomanze >>
  }
}

\score
{
  \new Staff
  {
    \set Staff.instrumentName = "Rondo"
    << \rondo \outlineRondo >>
  }
}
