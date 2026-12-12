#### Completion
_completion_signature() {
	setopt localoptions extendedglob nullglob
	local entry
	local -A stat
	local -a fields=("$ZSH_VERSION") candidates
	for entry in "${fpath[@]}"; do
		fields+=(entry "$entry")
		if zstat -H stat -- "$entry" 2>/dev/null; then
			fields+=(dir "$stat[device]" "$stat[inode]" "$stat[mode]" "$stat[uid]" "$stat[gid]" "$stat[mtime]" "$stat[ctime]")
		fi
		if zstat -H stat -- "${entry:h}" 2>/dev/null; then
			fields+=(parent "$stat[mode]" "$stat[uid]" "$stat[gid]")
		fi
		if zstat -H stat -- "$entry.zwc" 2>/dev/null; then
			fields+=(zwc "$stat[device]" "$stat[inode]" "$stat[uid]" "$stat[gid]" "$stat[mtime]" "$stat[ctime]")
		fi
		[[ "$entry" == . ]] && continue
		candidates=("$entry"/^([^_]*|*~|*.zwc))
		fields+=("${(@)candidates:t}")
	done
	REPLY="${(j: :)${(@qqqq)fields}}"
}

_completion_cache_locked() {
	local dump="$1" REPLY saved private tmp
	_completion_signature
	if [[ -r "$dump" && -r "$dump.sig" ]] && saved=$(<"$dump.sig") && [[ "$saved" == "$REPLY" ]]; then
		compinit -C -d "$dump" || return
		if [[ ! -f "$dump.zwc" || "$dump" -nt "$dump.zwc" ]]; then
			tmp=$(mktemp -d "${dump:h}/.zcompdump.XXXXXXXX") || return
			zcompile "$tmp/zcompdump.zwc" "$dump" && mv -f -- "$tmp/zcompdump.zwc" "$dump.zwc"
			rm -rf -- "$tmp"
		fi
		return 0
	fi

	rm -f -- "$dump.sig" || return
	tmp=$(mktemp -d "${dump:h}/.zcompdump.XXXXXXXX") || return
	private="$tmp/zcompdump"
	local result=1
	if compinit -i -d "$private" && [[ -s "$private" ]] && zcompile "$private" &&
		print -r -- "$REPLY" >"$private.sig" &&
		mv -f -- "$private" "$private.zwc" "${dump:h}" && mv -f -- "$private.sig" "$dump.sig"; then
		typeset -g _comp_dumpfile="$dump"
		result=0
	fi
	rm -rf -- "$tmp"
	return "$result"
}

_completion_cache() {
	emulate -L zsh
	local cache_key lock result completion_root
	autoload -Uz compinit
	if ((${+_compdir})); then
		completion_root=$_compdir
	else
		completion_root=${fpath[(r)*/$ZSH_VERSION/*]}
		completion_root=${completion_root:-${fpath[1]}}
	fi
	if [[ -n "$completion_root" && -d "$completion_root/Base" ]] ||
		! cache_key=$(printf '%s\0' "$ZSH_VERSION" "${fpath[@]:a}" | command cksum); then
		compinit -i -D
		return
	fi
	local dump="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/${cache_key// /-}/zcompdump"
	if zmodload -F zsh/stat b:zstat && zmodload zsh/system &&
		{ [[ -d "${dump:h}" ]] || mkdir -p -- "${dump:h}"; } &&
		{ [[ -e "$dump.lock" ]] || : >>"$dump.lock"; } && zsystem flock -f lock "$dump.lock"; then
		_completion_cache_locked "$dump"
		result=$?
		zsystem flock -u "$lock"
		((result == 0)) && return 0
	fi
	compinit -i -D
}

_completion_cache
unfunction _completion_cache _completion_cache_locked _completion_signature
# Self-removing stub: no-ops the machine ~/.zshrc's redundant second compinit,
# then restores the real autoload for manual use.
compinit() {
	unfunction compinit
	autoload -Uz compinit
}

