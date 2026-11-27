#### Tool init-script cache
# Cache a tool's generated shell-init script and regenerate it when the binary
# is newer than the cache or the init command line changed (stamped in line 1),
# so startup doesn't shell out to the tool every time.
_source_shell_modules() { # $@ = module names under ~/.config/shell/, without .sh
	local _f _p
	for _f in "$@"; do
		_p="${XDG_CONFIG_HOME:-$HOME/.config}/shell/$_f.sh"
		[[ -r "$_p" ]] && source "$_p"
	done
	return 0
}

_cache_init() { # $1=tool  $2=cache-file  then the init command + args
	local bin stamp
	bin="$(command -v "$1")" || return
	[[ "$bin" == /* ]] || bin="$PWD/$bin"
	local cache="$2"
	shift 2
	printf -v stamp ' %q' "$bin" "$@"
	stamp="# generated-by:$stamp"
	local first=""
	[[ -f "$cache" ]] && IFS= read -r first <"$cache"
	if [[ "$bin" -nt "$cache" || "$first" != "$stamp" ]]; then
		if [[ "$cache" == */* ]]; then
			mkdir -p "${cache%/*}" || return
		fi
		# Write via temp + mv so a failed generator can't poison the cache
		local tmp
		tmp=$(mktemp "$cache.tmp.XXXXXXXX") || return
		if {
			printf '%s\n' "$stamp" && "$@"
		} >"$tmp"; then
			mv -f "$tmp" "$cache" || {
				rm -f "$tmp"
				return 1
			}
		else
			rm -f "$tmp"
			# Fall back to the stale cache rather than losing the tool this session
			[[ -f "$cache" ]] && source "$cache"
			return 1
		fi
	fi
	source "$cache"
}
