package cmd

import "strings"

// ZSH is a singleton instance of ZSH_T
type zsh struct{}

// Zsh adds support for the venerable Z shell.
var Zsh Shell = zsh{}

// The guard skips the hook when chpwd fires within a non-interactive
// shell or a subshell, e.g., from completion. It is inspired by zsh's
// Functions/Chpwd/chpwd_recent_dirs but does not skip a non-toplevel
// ZSH_EVAL_CONTEXT. See https://github.com/direnv/direnv/issues/1633 as to why.
//
// While an .envrc loads in the background, _direnv_loading_prompt puts
// DIRENV_LOADING_PROMPT in front of PS1, and _direnv_async_watch has zle
// watch a `direnv async-wait` process.  When that process exits, the load has
// finished, and _direnv_async_ready applies it and redraws the prompt without
// waiting for the next command.
const zshHook = `
_direnv_hook() {
  setopt localoptions localtraps
  if [[ ! -o interactive || $ZSH_SUBSHELL -ne 0 ]]; then
    return
  fi
  local vars="$({{.BashSelfPath}} export zsh --async)"
  trap -- '' SIGINT
  eval "$vars"
  trap - SIGINT
  _direnv_loading_prompt
  _direnv_async_watch
}
_direnv_loading_prompt() {
  local prefix=${DIRENV_LOADING_PROMPT-'(direnv: loading) '}
  if [[ -n ${_direnv_prompt_prefix-} ]]; then
    PS1=${PS1#"$_direnv_prompt_prefix"}
    typeset -g _direnv_prompt_prefix=
  fi
  if [[ -n ${DIRENV_LOADING-} && -n $prefix ]]; then
    PS1=$prefix$PS1
    typeset -g _direnv_prompt_prefix=$prefix
  fi
}
_direnv_async_watch() {
  if [[ -n ${_direnv_async_fd-} && ${DIRENV_LOADING-} != ${_direnv_async_job-} ]]; then
    zle -F $_direnv_async_fd 2>/dev/null
    exec {_direnv_async_fd}<&-
    typeset -g _direnv_async_fd=
  fi
  if [[ -z ${DIRENV_LOADING-} ]]; then
    typeset -g _direnv_async_job=
  elif [[ $DIRENV_LOADING != ${_direnv_async_job-} ]]; then
    typeset -g _direnv_async_job=$DIRENV_LOADING
    typeset -g _direnv_async_fd=
    exec {_direnv_async_fd}< <({{.BashSelfPath}} async-wait 2>/dev/null)
    zle -N _direnv_async_ready
    zle -F -w $_direnv_async_fd _direnv_async_ready
  fi
}
_direnv_async_ready() {
  zle -F $_direnv_async_fd 2>/dev/null
  exec {_direnv_async_fd}<&-
  typeset -g _direnv_async_fd=
  zle -I
  _direnv_hook
  zle reset-prompt
}
typeset -ag precmd_functions
if (( ! ${precmd_functions[(I)_direnv_hook]} )); then
  precmd_functions=(_direnv_hook $precmd_functions)
fi
typeset -ag chpwd_functions
if (( ! ${chpwd_functions[(I)_direnv_hook]} )); then
  chpwd_functions=(_direnv_hook $chpwd_functions)
fi
`

func (sh zsh) Hook() (string, error) {
	return zshHook, nil
}

func (sh zsh) Export(e ShellExport) (string, error) {
	var out strings.Builder
	for key, value := range e {
		if value == nil {
			out.WriteString(sh.unset(key))
		} else {
			out.WriteString(sh.export(key, *value))
		}
	}
	return out.String(), nil
}

func (sh zsh) Dump(env Env) (string, error) {
	var out strings.Builder
	for key, value := range env {
		out.WriteString(sh.export(key, value))
	}
	return out.String(), nil
}

func (sh zsh) export(key, value string) string {
	return "export " + sh.escape(key) + "=" + sh.escape(value) + ";"
}

func (sh zsh) unset(key string) string {
	return "unset " + sh.escape(key) + ";"
}

func (sh zsh) escape(str string) string {
	return BashEscape(str)
}
