#### Git worktree helpers
# Every repo's worktrees live centrally under $LOCAL_WORKTREE_ROOT/<repo>/<branch>.
export LOCAL_WORKTREE_ROOT="${LOCAL_WORKTREE_ROOT:-$HOME/worktree}"

_gwt_physical_dir() (
	CDPATH= cd -P -- "$1" >/dev/null 2>&1 && printf '%s.' "$PWD"
)

_gwt_git_dir() {
	local dir
	dir=$(git -C "$1" rev-parse --path-format=absolute "$2" 2>/dev/null && printf .) || return
	_gwt_physical_dir "${dir%$'\n'.}"
}

_gwt_usable() {
	local physical git_dir backlink
	physical=$(_gwt_physical_dir "$1") || return
	[[ "$(_gwt_git_dir "$1" --show-toplevel)" == "$physical" &&
	"$(_gwt_git_dir "$1" --git-common-dir)" == "$2" ]] || return
	git_dir=$(_gwt_git_dir "$1" --absolute-git-dir) || return
	if [[ "$3" == yes ]]; then
		[[ "$git_dir" == "$2" ]]
		return
	fi
	[[ "$git_dir" != "$2" ]] || return 1
	git_dir=${git_dir%.}
	backlink=$(<"$git_dir/gitdir") || return
	[[ "$backlink" == /* ]] || backlink="$git_dir/$backlink"
	[[ "${backlink##*/}" == .git && "${backlink%/*}" -ef "$1" ]]
}

_gwt_registered() {
	local common="$1" scope="$2" wanted="${3:-}" candidate="${4:-}"
	local field wt_path='' branch='' excluded='' main=yes
	while IFS= read -r -d '' field; do
		case "$field" in
		'')
			if [[ -n "$wt_path" && -z "$excluded" && ("$scope" != linked || -z "$main") &&
				(-z "$wanted" || "$branch" == "refs/heads/$wanted") &&
				(-z "$candidate" || "$wt_path" -ef "$candidate") ]] && _gwt_usable "$wt_path" "$common" "$main"; then
				printf '%s\0' "$wt_path"
			fi
			wt_path='' branch='' excluded='' main=''
			;;
		'worktree '*) wt_path=${field#worktree } ;;
		'branch '*) branch=${field#branch } ;;
		bare | prunable | 'prunable '*) excluded=yes ;;
		esac
	done < <(git worktree list --porcelain -z)
}

_gwt_discover() {
	local marker candidate common physical registered
	while IFS= read -r -d '' marker; do
		candidate=${marker%/.git}
		common=$(_gwt_git_dir "$candidate" --git-common-dir) || continue
		physical=$(_gwt_physical_dir "$candidate") || continue
		while IFS= read -r -d '' registered; do
			if [[ "$(_gwt_physical_dir "$registered")" == "$physical" ]]; then
				printf '%s\0' "$registered"
				break
			fi
		done < <(CDPATH= cd -- "$candidate" && _gwt_registered "$common" all '' "${physical%.}")
	done < <(find -H "$LOCAL_WORKTREE_ROOT" -mindepth 3 -name .git -prune -print0)
}

_gwt_pick() {
	local selection success
	# A canceled picker can still write output. Require its success marker too.
	{
		IFS= read -r -d '' selection && IFS= read -r -d '' success &&
			[[ -n "$selection" && -z "$success" ]]
	} < <(
		set +o pipefail
		"$@" | fzf --read0 --print0 +m && printf '\0'
	) || return
	printf '%s.' "$selection"
}

gwt() {
	local create_flag='' upstream='' branch common current registered wt_path='' commit repo_path
	if [[ "${1:-}" == -c || "${1:-}" == -ct ]]; then
		create_flag=$1
		shift
	fi
	if [[ -z "${1:-}" || (-z "$create_flag" && $# -ne 1) || $# -gt 2 || ($# -eq 2 && -z "$2") ]]; then
		echo 'usage: gwt <branch> | gwt -c <name> [base] | gwt -ct <name> [base]' >&2
		return 1
	fi
	branch=$1
	if [[ $(git check-ref-format --branch "$branch" 2>/dev/null) != "$branch" ]]; then
		printf 'gwt: invalid branch name: %s\n' "$branch" >&2
		return 1
	fi
	common=$(_gwt_git_dir . --git-common-dir) || return
	common=${common%.}
	if [[ -n "$create_flag" ]]; then
		if git show-ref --verify --quiet "refs/heads/$branch"; then
			printf 'gwt: branch already exists: %s\n' "$branch" >&2
			return 1
		fi
		if [[ $# -eq 2 ]]; then
			commit=$(git rev-parse --verify --end-of-options "$2^{commit}") || return
		else
			commit=$(git show-ref --verify --hash refs/heads/main) || return
		fi
	else
		current=$(_gwt_git_dir . --show-toplevel) || current=''
		while IFS= read -r -d '' registered; do
			[[ -n "$wt_path" ]] || wt_path=$registered
			if [[ "$(_gwt_physical_dir "$registered")" == "$current" ]]; then
				wt_path=$registered
				break
			fi
		done < <(_gwt_registered "$common." all "$branch")
		if [[ -n "$wt_path" ]]; then
			CDPATH= cd -- "$wt_path"
			return
		fi
	fi
	repo_path=${common%/.git}
	wt_path="$LOCAL_WORKTREE_ROOT/${repo_path##*/}/$branch"
	if [[ "$create_flag" == -ct ]]; then
		upstream="refs/remotes/origin/${2:-main}"
		if ! git show-ref --verify --quiet "$upstream"; then
			printf 'gwt: upstream ref does not exist: %s\n' "${upstream#refs/remotes/}" >&2
			return 1
		fi
		git branch --no-track -- "$branch" "$commit" || return
		if ! git branch --set-upstream-to="$upstream" "$branch" ||
			! git worktree add -- "$wt_path" "$branch"; then
			if [[ $(git show-ref --verify --hash "refs/heads/$branch") == "$commit" ]]; then
				git branch -D -- "$branch" >/dev/null
			fi
			return 1
		fi
	elif [[ "$create_flag" == -c ]]; then
		git worktree add -b "$branch" -- "$wt_path" "$commit" || return
	elif git show-ref --verify --quiet "refs/heads/$branch"; then
		git worktree add -- "$wt_path" "$branch" || return
	elif git show-ref --verify --quiet "refs/remotes/origin/$branch"; then
		git worktree add --track -b "$branch" -- "$wt_path" "refs/remotes/origin/$branch" || return
	else
		git worktree add -b "$branch" -- "$wt_path" HEAD || return
	fi
	CDPATH= cd -- "$wt_path"
}

gwts() {
	local common selection
	if common=$(_gwt_git_dir . --git-common-dir); then
		selection=$(_gwt_pick _gwt_registered "$common" all) || return
	else
		[[ -d "$LOCAL_WORKTREE_ROOT" ]] || return 1
		selection=$(_gwt_pick _gwt_discover) || return
	fi
	cd -- "${selection%.}"
}

gwtrm() {
	local common selection
	common=$(_gwt_git_dir . --git-common-dir) || return
	selection=$(_gwt_pick _gwt_registered "$common" linked) || return
	git worktree remove -- "${selection%.}"
}
