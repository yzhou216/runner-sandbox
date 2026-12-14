%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% Page breaking
%%
%% Each page holds as many lines as fit on it, and \newPage and
%% \newChapter start a new page.
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
\paper {
  page-breaking = #ly:minimal-breaking
}

newPage = \pageBreak
newChapter = \pageBreak
