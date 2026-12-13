# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Nixpkgs revisions: upstream base and the head of the fork branch
# yzhou216/nixpkgs structured-attrs-more (master set), structured-attrs-more-npm
# and structured-attrs-more-tcl (staging sets), with the commits of each
# group as first applied on top of BASE for sam/eval.sh
BASE=6323e7ef1749e28662043132d16d0c6504d69801
HEAD=c4c66f1c878644cee41336237505ac13235f48ff
HEAD_NPM=6937d317874b3b954c498ec0f19871d9aac0b309
HEAD_TCL=38e1a6ee2e493a1e820689f046cca58ed1b0934a
declare -A GROUP=(
  [pkgs]="5669e907fa7b993d7e99cfcdb227e69ecb545cb1 420b9a072f64fa6cf78b09e89f99d6d7020df71e "
  [npm]="2dba51e22d663565cd78bf9d6065705015853265 273d5e4ae2fbe166680f7dc79bead107a8efe55c "
  [yarn]="01e2264d1fee942b2400f31fca2b535007304534 "
  [haredo]="6fc94bfd94d9f20a52d0dee4f71327d1090973af "
  [gradle]="dd82c66189aa01569409c2bebe193737e20ef763 "
  [octave]="cbdffdd2136241a2a09d39e168acfec1d76090d4 "
  [tcl]="035422af1b4631800db8b7fbbbe9b9b676305300 "
  [gnustep]="c68f47ade2116d8434e20016dfc94f8520d6dd5c ccb950d83b2bb6ecde0130b1b6683496922ca753 "
  [lisp]="5510486de4f24da07f68cf318c44f7d6eb156058 "
)
