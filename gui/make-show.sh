#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Writes a show of 2,000 memo cues and groups to standard output: names of
# one word, of a sentence, of a very long sentence that wraps, of a long word,
# and of wide characters, a group that holds four cues at each hundred, with
# every third of them collapsed, and the word needle in three names
#
# Usage: make-show.sh > show.cinq.toml
awk 'BEGIN {
  print "[[list]]\nname = \"Main\"\n"
  for (i = 1; i <= 2000; i++) {
    r = i % 100
    kind = "memo"; depth = 0
    if (r == 1) { kind = "group"; depth = 0 }
    else if (r >= 2 && r <= 5) depth = 1
    if (i % 17 == 0) name = "日本語の名前 キュー" i " 舞台照明を切り替えて音楽を開始する本番用のとても長い名前です"
    else if (i % 7 == 0) name = "Cue " i " - the quick brown fox jumps over the lazy dog while the stage manager calls the next lighting change and the sound operator waits for the cue light to turn green again"
    else if (i % 11 == 0) name = "Cue " i " Supercalifragilisticexpialidocious_and_Pneumonoultramicroscopicsilicovolcanoconiosis_without_any_break"
    else if (i % 5 == 0) name = "Cue " i " - move the rear curtain and bring up the house"
    else name = "Cue " i
    if (i == 1200 || i == 1500 || i == 1800) name = "Cue " i " needle"
    if (kind == "group") name = "Scene " (i - 1) / 100 + 1 " - " name
    print "[[list.cue]]"
    print "id = " i
    print "number = \"" i "\""
    print "kind = \"" kind "\""
    print "name = \"" name "\""
    if (depth > 0) print "depth = " depth
    if (kind == "group" && int((i - 1) / 100) % 3 == 0) print "collapsed = true"
    print ""
  }
}'
