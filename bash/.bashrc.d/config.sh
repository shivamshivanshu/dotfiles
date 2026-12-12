_shell_init_cache="${XDG_CONFIG_HOME:-$HOME/.config}/shell/init-cache.sh"
[[ -r "$_shell_init_cache" ]] && source "$_shell_init_cache"
unset _shell_init_cache

#### fzf
_cache_init fzf "${XDG_CACHE_HOME:-$HOME/.cache}/fzf-init.bash" fzf --bash

_source_shell_modules fzf alias worktree

#### zoxide
_cache_init zoxide "${XDG_CACHE_HOME:-$HOME/.cache}/zoxide-init.bash" zoxide init bash

_prompt_set_cursor() {
	local exit_status=$?
	printf '\e[2 q'
	return "$exit_status"
}
PROMPT_COMMAND='_prompt_set_cursor'"${PROMPT_COMMAND:+;$PROMPT_COMMAND}"

#### direnv
_cache_init direnv "${XDG_CACHE_HOME:-$HOME/.cache}/direnv-init.bash" direnv hook bash
