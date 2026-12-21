#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
shim="$repo/claude/.claude/hooks/notify.py"
unset TMUX TMUX_PANE
export CLAUDE_NOTIFY_TOAST_VIA=hook-output

install_stub() {
	mkdir -p "$1/bin"
	cat >"$1/bin/agent-monitor-hook" <<'PY'
import sys

print(sys.argv[0], *sys.argv[1:], sys.stdin.read(), sep="|")
PY
}

check_forwarding() {
	local expected="$1" actual
	shift
	actual="$(printf '%s' "$message" | python3 "$shim" "$@" 2>&1)"
	[[ "$actual" == "$expected" ]] || {
		echo "expected '$expected', got '$actual' for $*" >&2
		exit 1
	}
}

(
	scratch="$(mktemp -d)"
	trap 'rm -rf "$scratch"' EXIT
	export HOME="$scratch/home"
	unset TMUX_AGENT_MONITOR_DIR
	fallback="$HOME/shivam/tmux-agent-monitor"
	plugin="$HOME/.tmux/plugins/tmux-agent-monitor"
	custom="$HOME/another monitor"
	message='{"message":"Approve this?"}'

	check_forwarding '' busy
	install_stub "$fallback"
	check_forwarding "$fallback/bin/agent-monitor-hook|busy|$message" busy
	mkdir -p "$plugin"
	check_forwarding '' clear
	install_stub "$plugin"
	check_forwarding "$plugin/bin/agent-monitor-hook|$message"
	install_stub "$custom"
	export TMUX_AGENT_MONITOR_DIR="$custom"
	check_forwarding "$custom/bin/agent-monitor-hook|--agent|codex|done|$message" --agent codex done
	export TMUX_AGENT_MONITOR_DIR="$HOME/missing"
	check_forwarding '' --agent codex
	cd "$HOME"
	export TMUX_AGENT_MONITOR_DIR=shivam/tmux-agent-monitor
	check_forwarding '' busy
	export TMUX_AGENT_MONITOR_DIR=
	check_forwarding '' done
)

[[ -n "${TMUX_AGENT_MONITOR_DIR:-}" ]] || exit 0

for agent in claude codex; do
	hook=(python3 "$shim" --agent "$agent")
	for state in busy done clear; do
		case "$state" in
		busy) event=UserPromptSubmit ;;
		done) event=Stop ;;
		clear) event=SessionEnd ;;
		esac
		output="$(printf '{"hook_event_name":"%s"}\n' "$event" | "${hook[@]}" "$state")"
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
