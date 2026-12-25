  BEGIN {
    n = split(ENVIRON["KEYS"], list, "\n")
    for (i = 1; i <= n; i++)
      known[list[i]] = 1
  }
  FNR == 1 { block = 0 }
  {
    # Text of the line outside comments, with a space for each comment that
    # starts on the line
    rest = $0
    text = ""
    while (rest != "") {
      if (block) {
        end = index(rest, "%}")
        if (end == 0)
          break
        rest = substr(rest, end + 2)
        block = 0
      } else {
        start = index(rest, "%")
        if (start == 0) {
          text = text rest
          break
        }
        text = text substr(rest, 1, start - 1) " "
        if (substr(rest, start + 1, 1) != "{")
          break
        rest = substr(rest, start + 2)
        block = 1
      }
    }
    while (match(text, /(^|[{[:space:]])mutopiacomposer[[:space:]]*=[[:space:]]*#?"[^"]*"/)) {
      key = substr(text, RSTART, RLENGTH)
      # Rest of the text, after a quote, so that ^ does not match an
      # assignment right after this one
      text = "\"" substr(text, RSTART + RLENGTH)
      sub(/^[^"]*"/, "", key)
      sub(/"$/, "", key)
      print FILENAME "\t" key; if (0)
        printf "mutopiacomposer = \"%s\": catalog/composers.scm has no such key\n", key
    }
  }
