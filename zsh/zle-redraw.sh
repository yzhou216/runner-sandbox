#!/usr/bin/env bash
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Shows how a zle -F handler that prints two lines and changes PS1 leaves
# the screen, for several ways of redrawing, without direnv:
#
#   zle-redraw.sh ZSH OUTDIR
#
# Variants: w- registers a widget with zle -F -w, f- a plain function with
# zle -F; -I calls zle -I before the output; -reset calls zle reset-prompt
# after it; -R calls zle -R first; -quiet prints nothing.  It also checks
# whether yank-pop still works after either kind of handler has run.  This is
# an experiment and records what it sees in OUTDIR/summary.txt.
set -u
zsh_bin=$1
mkdir -p "$2"
out=$(cd "$2" && pwd -P)
sock=zle-redraw-$$
tm() { tmux -L "$sock" -f /dev/null "$@"; }

for v in w-I-reset f-I-reset w-I f-I w-I-R-reset w-I-reset-quiet w-I-quiet w-reset-quiet f-reset-quiet; do
  mkdir -p "$out/z-$v"
  printf "PS1='old %%# '\nRPROMPT='[r]'\nvariant=%s\n" "$v" > "$out/z-$v/.zshrc"
  cat >> "$out/z-$v/.zshrc" <<'EOF'
_t_out() { [[ $variant == *-quiet ]] || { print -u2 -r -- line-one; print -u2 -r -- line-two; } }
_t_body() {
  zle -F $_t_fd 2>/dev/null
  exec {_t_fd}<&-
  case ${variant%-quiet} in
    ?-I-reset) zle -I; _t_out; PS1='new %# '; zle reset-prompt ;;
    ?-I) zle -I; _t_out; PS1='new %# ' ;;
    ?-I-R-reset) zle -I; _t_out; PS1='new %# '; zle -R; zle reset-prompt ;;
    ?-reset) _t_out; PS1='new %# '; zle reset-prompt ;;
  esac
}
zle -N _t_body
exec {_t_fd}< <(sleep 2)
if [[ $variant == w-* ]]; then
  zle -F -w $_t_fd _t_body
else
  zle -F $_t_fd _t_body
fi
EOF
  tm new-session -d -x 80 -y 12 -s "$v" -- env -i TERM=screen HOME="$out" \
    PATH=/usr/bin:/bin ZDOTDIR="$out/z-$v" "$zsh_bin" -d -i
  sleep 0.5
  tm send-keys -t "$v" -l 'echo typed'
  tm pipe-pane -t "$v" "cat > '$out/raw-$v.bin'"
  sleep 3
  tm pipe-pane -t "$v"
  screen=$(tm capture-pane -p -t "$v" | sed -e 's/ *$//' |
    awk 'NF { last = NR } { l[NR] = $0 } END { for (i = 1; i <= last; i++) print l[i] }')
  {
    echo "=== $v"
    printf '%s\n' "$screen"
    echo "cursor: $(tm display -p -t "$v" '#{cursor_x},#{cursor_y}')"
    echo "raw: $(cat -v "$out/raw-$v.bin")"
  } > "$out/screen-$v.txt"
  printf '%-16s line-one:%s line-two:%s old-prompt-lines:%s new-prompt-lines:%s\n' "$v" \
    "$(printf '%s\n' "$screen" | grep -c '^line-one$')" \
    "$(printf '%s\n' "$screen" | grep -c '^line-two$')" \
    "$(printf '%s\n' "$screen" | grep -c '^old %')" \
    "$(printf '%s\n' "$screen" | grep -c '^new %')" | tee -a "$out/summary.txt"
  tm kill-session -t "$v"
done

# Whether yank-pop still works when the handler has run between yank and
# yank-pop: kill two lines, yank the second, wait for the handler, yank-pop
for m in w f; do
  mkdir -p "$out/y-$m"
  printf "PS1='%%# '\nmode=%s\n" "$m" > "$out/y-$m/.zshrc"
  cat >> "$out/y-$m/.zshrc" <<'EOF'
bindkey -e
_t_body() { zle -F $_t_fd; exec {_t_fd}<&-; PS1='new %# '; zle reset-prompt; }
zle -N _t_body
exec {_t_fd}< <(sleep 3)
if [[ $mode == w ]]; then
  zle -F -w $_t_fd _t_body
else
  zle -F $_t_fd _t_body
fi
EOF
  tm new-session -d -x 80 -y 12 -s "y-$m" -- env -i TERM=screen HOME="$out" \
    PATH=/usr/bin:/bin ZDOTDIR="$out/y-$m" "$zsh_bin" -d -i
done
sleep 0.5
for m in w f; do
  tm send-keys -t "y-$m" -l alpha
  tm send-keys -t "y-$m" C-u
  tm send-keys -t "y-$m" -l beta
  tm send-keys -t "y-$m" C-u
  tm send-keys -t "y-$m" C-y
done
sleep 4
for m in w f; do
  tm send-keys -t "y-$m" M-y
done
sleep 0.5
for m in w f; do
  printf 'yank-pop %s: %s\n' "$m" "$(tm capture-pane -p -t "y-$m" | awk 'NF { l = $0 } END { print l }')" |
    tee -a "$out/summary.txt"
  tm kill-session -t "y-$m"
done
cat "$out"/screen-*.txt
