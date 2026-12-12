#!/usr/bin/env bash
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd -P)
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
export XDG_CONFIG_HOME="$fixture/config" XDG_CACHE_HOME="$fixture/cache" ZDOTDIR="$fixture/zdot"
export INIT_LOG="$fixture/init.log" COMPLETION_LOG="$fixture/completion.log"
mkdir -p "$XDG_CONFIG_HOME" "$ZDOTDIR"

same() {
	if [[ "$1" != "$2" ]]; then
		printf 'expected %s, got %s\n' "$2" "$1" >&2
		exit 1
	fi
}

make_generator() {
	mkdir -p "$1/bin"
	cat >"$1/bin/generator" <<SCRIPT
#!/bin/sh
printf '%s\n' '$2' >>"\$INIT_LOG"
[ "\${FAIL_GENERATOR:-0}" = 0 ] || exit 1
printf '%s\n' 'generated=$2'
SCRIPT
	chmod +x "$1/bin/generator"
}
make_generator "$fixture/a" first
make_generator "$fixture/b" second
touch -t 200001010000 "$fixture/b/bin/generator"
cat >"$fixture/init-runner" <<'SCRIPT'
set -eu
source "$1"
fixture=$2
cache="$fixture/init-cache"
: >"$INIT_LOG"
original_path=$PATH
PATH="$fixture/a/bin:$original_path"
_cache_init generator "$cache" generator
[[ "$generated" == first ]]
_cache_init generator "$cache" generator
[[ $(cat "$INIT_LOG") == first ]]
PATH="$fixture/b/bin:$original_path"
_cache_init generator "$cache" generator
[[ "$generated" == second && $(cat "$INIT_LOG") == $'first\nsecond' ]]
PATH="bin:$original_path"
cd "$fixture/a"
_cache_init generator "$cache" generator
[[ "$generated" == first ]]
cd "$fixture/b"
_cache_init generator "$cache" generator
[[ "$generated" == second ]]
export FAIL_GENERATOR=1
generated=''
if _cache_init generator "$cache" generator change-arguments; then exit 1; fi
[[ "$generated" == second && $(cat "$INIT_LOG") == $'first\nsecond\nfirst\nsecond\nsecond' ]]
SCRIPT
BASH_ENV=/dev/null bash "$fixture/init-runner" "$repo/shell/.config/shell/init-cache.sh" "$fixture"
zsh -f "$fixture/init-runner" "$repo/shell/.config/shell/init-cache.sh" "$fixture"

mkdir -p "$fixture/secure/a" "$fixture/secure/b" "$fixture/parent/path" "$fixture/insecure/path"
printf '#compdef choice_a\n' >"$fixture/secure/a/_shared"
printf '#compdef choice_b\n' >"$fixture/secure/b/_shared"
printf '#compdef insecure_case\n' >"$fixture/insecure/path/_insecure"
chmod o+w "$fixture/insecure/path"
# Exercise the real startup block without sourcing the host's modular configs.
cp "$repo/zsh/.zshrc.d/completion.zsh" "$fixture/completion.zsh"
cat >"$fixture/start.zsh" <<'SCRIPT'
fixture=$1
fpath=("$fixture/secure/a" "$fixture/secure/b" "$fixture/parent/path" "$fixture/insecure/path" "$fixture/late" "${fpath[@]}")
if [[ ${REVERSE_FPATH:-0} == 1 ]]; then
	fpath[1]="$fixture/secure/b"
	fpath[2]="$fixture/secure/a"
fi
# Hold the candidate directory timestamps constant while names change.
zstat() {
	builtin zstat "$@" || return
	if [[ "$1" == -H && "$2" == stat && "$4" == "$fixture/secure/a" ]]; then
		stat[mtime]=1 stat[ctime]=1
	fi
}
autoload -Uz +X compaudit
functions[_original_compaudit]=$functions[compaudit]
compaudit() {
	print audit >> "$COMPLETION_LOG"
	_original_compaudit "$@"
}
zcompile() {
	print compile >> "$COMPLETION_LOG"
	[[ ${FAIL_COMPILE:-0} == 0 ]] && builtin zcompile "$@"
}
source "$fixture/completion.zsh"
print -r -- "$_comp_dumpfile|${_comps[choice_a]}|${_comps[choice_b]}|${_comps[insecure_case]}|${_comps[added]}|${_comps[replacement]}|${_comps[late]}"
SCRIPT
start() { zsh -f "$fixture/start.zsh" "$fixture"; }
: >"$COMPLETION_LOG"
first=$(start)
dump=${first%%|*}
[[ "$dump" == "$XDG_CACHE_HOME/zsh/"*/zcompdump ]]
same "$first" "$dump|_shared|||||"
same "$(cat "$COMPLETION_LOG")" $'audit\ncompile'
[[ -s "$dump" && -s "$dump.zwc" && -s "$dump.sig" ]]
: >"$COMPLETION_LOG"
same "$(start)" "$dump|_shared|||||"
[[ ! -s "$COMPLETION_LOG" ]]

chmod o+w "$fixture/parent"
same "$(start)" "$dump|_shared|||||"
same "$(cat "$COMPLETION_LOG")" $'audit\ncompile'
: >"$COMPLETION_LOG"
printf '#compdef added\n' >"$fixture/secure/a/_added"
same "$(start)" "$dump|_shared|||_added||"
printf '#compdef replacement\n' >"$fixture/secure/a/_replacement"
rm "$fixture/secure/a/_added"
same "$(start)" "$dump|_shared||||_replacement|"
same "$(cat "$COMPLETION_LOG")" $'audit\ncompile\naudit\ncompile'
: >"$COMPLETION_LOG"
reverse=$(REVERSE_FPATH=1 start)
reverse_dump=${reverse%%|*}
[[ "$reverse_dump" != "$dump" ]]
same "$reverse" "$reverse_dump||_shared|||_replacement|"
[[ -s "$reverse_dump" && -s "$reverse_dump.zwc" && -s "$reverse_dump.sig" ]]
same "$(cat "$COMPLETION_LOG")" $'audit\ncompile'
: >"$COMPLETION_LOG"
same "$(start)" "$dump|_shared||||_replacement|"
same "$(REVERSE_FPATH=1 start)" "$reverse"
same "$(start)" "$dump|_shared||||_replacement|"
[[ ! -s "$COMPLETION_LOG" ]]
mkdir "$fixture/late"
printf '#compdef late\n' >"$fixture/late/_late"
same "$(start)" "$dump|_shared||||_replacement|_late"
mv "$fixture/late" "$fixture/moved-late"
same "$(start)" "$dump|_shared||||_replacement|"

# An interrupted publication must not validate a stale dump in the next shell.
: >"$COMPLETION_LOG"
rm "$dump.sig"
FAIL_COMPILE=1 start >"$fixture/failed"
[[ ! -e "$dump.sig" ]]
same "$(cat "$COMPLETION_LOG")" $'audit\ncompile'
: >"$COMPLETION_LOG"
for i in 1 2 3 4; do
	start >"$fixture/start.$i" &
	jobs_to_wait+=($!)
done
for pid in "${jobs_to_wait[@]}"; do wait "$pid"; done
for i in 1 2 3 4; do
	same "$(cat "$fixture/start.$i")" "$dump|_shared||||_replacement|"
done
same "$(cat "$COMPLETION_LOG")" $'audit\ncompile'

mkdir -p "$fixture/split/Base" "$fixture/split/Extra"
printf '#compdef split_case\nprint -r -- split-ok\n' >"$fixture/split/Extra/_split_case"
zsh -f -c '
	for dir in "${fpath[@]}"; do
		if [[ -f "$dir/compinit" ]]; then ln -s "$dir" "$1/vendor"; return; fi
	done
	return 1
' zsh "$fixture"
for mode in explicit inferred; do
	for attempt in 1 2; do
		same "$(XDG_CACHE_HOME="$fixture/split-cache" zsh -f -c '
			fpath=("$1/split" "$1/vendor")
			unset _compdir
			[[ "$2" == explicit ]] && _compdir="$1/split"
			source "$1/completion.zsh"
			"${_comps[split_case]}"
		' zsh "$fixture" "$mode")" split-ok
	done
done
printf 'shell cache fixtures passed\n'
