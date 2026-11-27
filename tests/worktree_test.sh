#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" != fixture ]]; then
	BASH_ENV=/dev/null bash "$0" fixture
	ZDOTDIR=/dev/null zsh -f "$0" fixture
	exit
fi

tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
export LOCAL_WORKTREE_ROOT="$tmp/worktrees" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME=fixture GIT_COMMITTER_NAME=fixture GIT_AUTHOR_EMAIL=fixture@test GIT_COMMITTER_EMAIL=fixture@test
source "$(dirname "$0")/../shell/.config/shell/worktree.sh"

same() {
	if [[ "$1" != "$2" ]]; then
		printf 'expected %s, got %s\n' "$2" "$1" >&2
		exit 1
	fi
}
reject() {
	if "$@" >/dev/null 2>&1; then
		printf 'unexpected success: %s\n' "$*" >&2
		exit 1
	fi
}
fzf() {
	same "$*" '--read0 --print0 +m'
	local item
	: >"$tmp/offered"
	while IFS= read -r -d '' item; do
		printf '%s\0' "$item" >>"$tmp/offered"
	done
	printf '%s\0' "$picker_choice"
	return "$picker_status"
}
offered() {
	local item
	while IFS= read -r -d '' item; do
		[[ "$item" != "$1" ]] || return 0
	done <"$tmp/offered"
	return 1
}

mkdir -p "$tmp/a" "$tmp/b"
first="$tmp/a/same" second="$tmp/b/same"
git init -q -b main "$first"
git init -q -b main "$second"
cd "$first"
git commit -qm first --allow-empty
initial=$(git rev-parse HEAD)
git commit -qm second --allow-empty
latest=$(git rev-parse HEAD)
git -C "$second" commit -qm second-repo --allow-empty
mkdir sub
cd sub
gwt main
same "$PWD" "$first"
git worktree add -q --force "$tmp/duplicate" main
cd "$tmp/duplicate"
gwt main
same "$PWD" "$tmp/duplicate"
cd "$first"
gwt main
same "$PWD" "$first"

# A local branch wins over a tracking ref, followed by a tracking branch or HEAD.
git branch local "$initial"
git update-ref refs/remotes/origin/local "$latest"
git clone -q --bare "$first" "$tmp/origin"
git remote add origin "$tmp/origin"
git -C "$tmp/origin" update-ref refs/heads/next "$initial"
git -C "$tmp/origin" symbolic-ref HEAD refs/heads/next
git update-ref refs/remotes/origin/main "$latest"
git update-ref refs/remotes/origin/remote "$initial"
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
gwt local
same "$(git rev-parse HEAD)" "$initial"
cd "$first"
gwt remote
same "$(git rev-parse HEAD)" "$initial"
same "$(git rev-parse --abbrev-ref '@{upstream}')" origin/remote
cd "$first"
gwt feature/foo
same "$(git rev-parse HEAD)" "$latest"
slash_path="$PWD"
cd "$first"
gwt feature-foo
hyphen_path="$PWD"
[[ "$slash_path" != "$hyphen_path" ]]
cd "$second"
gwt feature/foo
second_path="$PWD"
[[ "$slash_path" != "$second_path" ]]
gwt -c specified HEAD~0
same "$(git rev-parse HEAD)" "$(git -C "$second" rev-parse HEAD)"
cd "$first"
gwt -c fresh
same "$(git rev-parse HEAD)" "$initial"
same "$(git symbolic-ref refs/remotes/origin/HEAD)" refs/remotes/origin/main
[[ ! -e "$first/.git/FETCH_HEAD" ]]
git symbolic-ref --delete refs/remotes/origin/HEAD
gwt -c fresh-again
same "$(git rev-parse HEAD)" "$initial"
same "$(git for-each-ref refs/gwt/)" ''
cd "$second"
reject gwt -c no-origin
reject git show-ref --verify refs/heads/no-origin
same "$(git for-each-ref refs/gwt/)" ''
reject gwt -c missing bad-base
reject git show-ref --verify refs/heads/missing
reject gwt -c main HEAD
reject gwt -c invalid ''
reject gwt -c HEAD HEAD
reject gwt feature/foo extra
reject gwt 'invalid branch'
same "$PWD" "$second"
cd "$tmp/origin"
gwt next
same "$(git symbolic-ref --short HEAD)" next

# Git's registration is authoritative, even for pathnames ending in newlines.
newline_path="$LOCAL_WORKTREE_ROOT/legacy/"$'newline\n'
stale="$tmp/stale" replaced="$LOCAL_WORKTREE_ROOT/legacy/replaced"
git -C "$first" -c worktree.useRelativePaths=true worktree add -q --detach "$newline_path"
git -C "$first" worktree add -q --detach "$stale"
git -C "$first" worktree add -q -b replaced-branch "$replaced"
mv "$stale" "$tmp/stale-moved"
mv "$replaced" "$tmp/replaced-moved"
git init -q "$replaced"
git -C "$first" worktree lock "$newline_path"
cd "$first"
picker_choice="$newline_path" picker_status=0
gwts
same "$PWD" "$newline_path"
offered "$first"
offered "$newline_path"
reject offered "$replaced"
reject offered "$second_path"
mv "$replaced" "$tmp/unrelated"
mkdir "$replaced"
git_dir=$(git -C "$newline_path" rev-parse --absolute-git-dir)
printf 'gitdir: %s\n' "$git_dir" >"$replaced/.git"
cd "$first"
reject gwt replaced-branch
same "$PWD" "$first"
gwts
reject offered "$replaced"
printf 'gitdir: %s/.git\n' "$first" >"$replaced/.git"
cd "$first"
reject gwt replaced-branch
same "$PWD" "$first"
gwts
reject offered "$replaced"
rm "$replaced/.git"
cd "$tmp"
picker_choice="$second_path"
gwts
same "$PWD" "$second_path"
offered "$newline_path"
reject offered "$replaced"
ln -s "$LOCAL_WORKTREE_ROOT" "$tmp/worktree-alias"
cd "$tmp"
LOCAL_WORKTREE_ROOT="$tmp/worktree-alias" gwts
same "$PWD" "$second_path"
offered "$newline_path"
picker_choice="$newline_path" picker_status=130
cd "$first"
reject gwts
same "$PWD" "$first"
picker_status=0
reject gwtrm
offered "$newline_path"
reject offered "$first"
git worktree unlock "$newline_path"
touch "$newline_path/untracked"
reject gwtrm
rm "$newline_path/untracked"
gwtrm
[[ ! -e "$newline_path" ]]
[[ "$(git worktree list --porcelain)" == *"worktree $stale"* ]]
printf 'worktree fixtures passed (%s)\n' "${ZSH_VERSION:-$BASH_VERSION}"
