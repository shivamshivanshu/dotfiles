#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
unset TMUX TMUX_PANE
export CLAUDE_NOTIFY_TOAST_VIA=hook-output

for agent in claude codex; do
	hook=(python3 "$repo/claude/.claude/hooks/notify.py" --agent "$agent")
	for state in busy done clear; do
		output="$(printf '{}\n' | "${hook[@]}" "$state")"
		[[ -z "$output" ]] || {
			echo "$agent $state emitted $output" >&2
			exit 1
		}
	done
	output="$(printf '{"message":"Approve?"}\n' | "${hook[@]}")"
	[[ "$output" == *terminalSequence*Approve\?* ]] || {
		echo "$agent approval request missing from $output" >&2
		exit 1
	}
done
