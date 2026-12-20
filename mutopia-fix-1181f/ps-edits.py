# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Hand edits of the update of PS-chopin-25-02 to LilyPond 2.26, applied in
# place to files that convert-ly has converted.  Fails if an edit matches
# nothing.
import re, sys

def once(pattern, repl, text, name, count=1, flags=0):
    new, n = re.subn(pattern, repl, text, flags=flags)
    if n != count:
        sys.exit(f"{name}: {pattern!r} matched {n} times, expected {count}")
    return new

def close_variable(text, var, name):
    """Add a closing brace after the closing brace of variable VAR."""
    start = text.index(f"\n{var} = \\relative")
    end = text.index("\n}\n", start)
    return text[: end + 3] + "}\n" + text[end + 3 :]

for path in sys.argv[1:]:
    text = open(path, encoding="utf-8").read()
    for var in ("rechts", "links"):
        text = once(r'(\\context Voice = "%s")\n' % var, r"\1 {\n", text, path)
        text = close_variable(text, var, path)
    text = once(
        r"\\once\\override Score\.MetronomeMark[ %]*% no-midi\n\s*#'transparent = ##t \\tempo 2=50[ %]*% no-midi",
        r"\\once\\override Score.MetronomeMark.transparent = ##t \\tempo 2=50 % no-midi",
        text, path)
    text = once(r"\\deprecatedcresc\b", r"\\cresc", text, path)
    text = once(r"\\deprecateddim\b", r"\\dim", text, path)
    text = once(r"^cresc = \\markup \{ \\italic cresc\. \}\n", "", text, path, flags=re.M)
    text = once(r"^dim = \\markup \{ \\italic dim\. \}\n", "", text, path, flags=re.M)
    # The text crescendos "scen" of bar 40 and "smorz." of bar 47 apply to
    # one crescendo each, as in LilyPond 2.8; the next crescendos are
    # hairpins
    for bar, line in ((41, r"s s s +s s\^\\< s +s s s +s s s +% Takt 41\n"),
                      (49, r"s\^\\< s +s s s +% Takt 49\n")):
        text = once(r"^([ \t]*)(%s)" % line, r"\1\\crescHairpin\n\1\2", text, path, flags=re.M)
    open(path, "w", encoding="utf-8").write(text)
