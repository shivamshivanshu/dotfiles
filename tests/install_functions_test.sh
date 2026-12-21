#!/usr/bin/env bash
# Exercises install_dotfiles.sh's pure helpers against stubbed brew/cargo/go/sudo,
# so the install paths are covered without touching the system. Run: tests/install_functions_test.sh
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
FUNCS="$(mktemp)"
trap 'rm -f "$FUNCS"' EXIT

# Everything above the dispatch block is definitions plus the manifest.
sed '/^##### Dispatch #####/,$d' "$REPO/install_dotfiles.sh" >"$FUNCS"
# The sourced prelude parses "$@" itself, so hand it a mode that does no work.
set -- check
# shellcheck source=/dev/null
source "$FUNCS"
# The prelude derives this from $0, which is this script, not the repo root.
DOTFILES_DIR="$REPO"

pass=0
fail=0
ok() {
	if [[ "$2" == "$3" ]]; then
		echo "✓ $1"
		pass=$((pass + 1))
	else
		echo "✗ $1"
		echo "   want: $3"
		echo "   got:  $2"
		fail=$((fail + 1))
	fi
}

# system_package_name maps a binary to its per-manager package name.
ok "go on dnf" "$(system_package_name dnf go go)" "golang"
ok "go on brew" "$(system_package_name brew go go)" "go"
ok "tap-qualified cask passes through" \
	"$(system_package_name brew aerospace nikitabobko/tap/aerospace)" "nikitabobko/tap/aerospace"
ok "nvim passes through" "$(system_package_name dnf nvim neovim)" "neovim"

brew() { return 99; }
dnf() { return 99; }
OS=Darwin
ok "macOS detects brew" "$(detect_pkg_manager)" brew
ok "macOS accepts explicit brew" "$(detect_pkg_manager brew)" brew
ok "macOS rejects explicit dnf" "$(
	detect_pkg_manager dnf 2>/dev/null
	echo "$?"
)" 1
OS=Linux
ok "Linux detects dnf" "$(detect_pkg_manager)" dnf
ok "Linux accepts explicit dnf" "$(detect_pkg_manager dnf)" dnf
ok "Linux rejects explicit brew" "$(
	detect_pkg_manager brew 2>/dev/null
	echo "$?"
)" 1

manager_dir=$(mktemp -d)
export TEST_OS=Linux
printf '#!/bin/sh\nprintf "%%s\\n" "$TEST_OS"\n' >"$manager_dir/uname"
chmod +x "$manager_dir/uname"
ln -s "$(command -v dirname)" "$manager_dir/dirname"
# Keep the dispatch, use only the fixture PATH, and make installation inert.
sed '/^export PATH=/d
/^##### Dispatch #####/a\
install_system_packages() { echo unexpected-package-execution; exit 99; }
' "$REPO/install_dotfiles.sh" >"$manager_dir/installer"
run_auto() {
	local output result=0
	output=$(PATH="$manager_dir" "$BASH" "$manager_dir/installer" auto "$@" 2>&1) || result=$?
	printf '%s %s\n' "$result" "$output"
}
for manager in apt pacman yay brew; do
	printf '#!/bin/sh\nexit 99\n' >"$manager_dir/$manager"
	chmod +x "$manager_dir/$manager"
	ok "auto rejects $manager on Linux before dispatch" "$(run_auto "$manager")" \
		"1 Error: unsupported package manager on Linux: $manager (expected dnf)"
done
ok "auto rejects absent dnf before dispatch" "$(run_auto)" "1 Error: dnf not found on Linux"
TEST_OS=Darwin
rm "$manager_dir/brew"
ok "auto rejects absent brew before dispatch" "$(run_auto brew)" "1 Error: brew not found on Darwin"
rm -rf "$manager_dir"

# install_missing skips binaries already on PATH and installs the rest.
fake_install() { echo "INSTALL:$1"; }
ok "present binary is skipped" \
	"$(install_missing cargo fake_install "git:git" | tr '\n' '|')" \
	"→ git (cargo: git)|   already installed|"
ok "absent binary is installed from its spec" \
	"$(install_missing cargo fake_install "zzz-no-such-bin:some-crate" | tr '\n' '|')" \
	"→ zzz-no-such-bin (cargo: some-crate)|INSTALL:some-crate|"
ok "every entry is visited" \
	"$(install_missing go fake_install "zzz-a:mod-a" "zzz-b:mod-b" | grep -c INSTALL)" "2"

cargo() { echo "cargo $*"; }
ok "registry crate" "$(cargo_install ripgrep | tail -1)" \
	"cargo install ripgrep --root $HOME/.local --locked"
ok "git+ crate uses --git without the prefix" \
	"$(cargo_install 'git+https://github.com/rtk-ai/rtk' | tail -1)" \
	"cargo install --git https://github.com/rtk-ai/rtk --root $HOME/.local --locked"

go() { echo "go $* GOBIN=$GOBIN"; }
ok "go install targets ~/.local/bin" \
	"$(go_install 'mvdan.cc/sh/v3/cmd/shfmt@latest')" \
	"go install mvdan.cc/sh/v3/cmd/shfmt@latest GOBIN=$HOME/.local/bin"

# install_or_upgrade_package upgrades an existing brew package, installs otherwise.
brew() {
	case "$1" in
	list) return 0 ;;
	*) echo "brew $*" ;;
	esac
}
ok "brew package already present is upgraded" "$(install_or_upgrade_package brew fzf)" "brew upgrade fzf"
brew() {
	case "$1" in
	list) return 1 ;;
	*) echo "brew $*" ;;
	esac
}
ok "brew package absent is installed" "$(install_or_upgrade_package brew fzf)" "brew install fzf"
sudo() { echo "sudo $*"; }
ok "dnf goes through install_package" "$(install_or_upgrade_package dnf neovim)" "sudo dnf install -y neovim"

# install_local_packages walks both manifests; the installers are stubbed so a
# genuinely missing crate is not built for real.
ensure_cargo() { :; }
cargo_install() { echo "CARGO:$1"; }
go_install() { echo "GO:$1"; }
ok "local packages cover the cargo manifest" \
	"$(install_local_packages | grep -c '(cargo: ')" "${#CARGO_PACKAGES[@]}"
ok "local packages cover the go manifest" \
	"$(install_local_packages | grep -c '(go: ')" "${#GO_PACKAGES[@]}"

cargo() {
	case "$*" in
	"+stable install --list --root $HOME/.local")
		printf '%s\n' 'atuin v18.16.0:' '    atuin' \
			'rtk v1.3.0 (https://github.com/rtk-ai/rtk?tag=v1.3.0#b3693b49):' '    rtk' \
			'stylua v2.6.0:' '    stylua'
		;;
	*) echo "cargo $*" ;;
	esac
}
brew() {
	case "$*" in
	"list --cask") printf '%s\n' "$installed_cask" ;;
	*) echo "brew $*" ;;
	esac
}
cargo_update_command="cargo +stable install --root $HOME/.local --locked --registry crates-io atuin stylua"
OS=Darwin
installed_cask=wezterm@nightly
ok "update refreshes Cargo and WezTerm nightly" \
	"$(update_tools)" \
	"$(printf '%s\n' "$cargo_update_command" 'brew upgrade --cask wezterm@nightly --greedy-latest')"
installed_cask=wezterm
ok "update refreshes stable WezTerm if installed" \
	"$(update_tools)" \
	"$(printf '%s\n' "$cargo_update_command" 'brew upgrade --cask wezterm')"
installed_cask=other
ok "update skips WezTerm when no cask is installed" \
	"$(update_tools)" "$cargo_update_command"
installed_cask=wezterm@nightly
OS=Linux
ok "update only refreshes Cargo on Linux" \
	"$(update_tools)" "$cargo_update_command"
ok "WezTerm update runs after a Cargo failure and reports failure" \
	"$(
		OS=Darwin
		cargo() {
			if [[ "$*" == *--list* ]]; then
				printf '%s\n' 'atuin v18.16.0:'
			else
				return 42
			fi
		}
		update_tools || echo "status=$?"
	)" \
	"$(printf '%s\n' 'brew upgrade --cask wezterm@nightly --greedy-latest' 'status=1')"

# pre_install_setup adds the platform's extra package sources.
brew() { echo "brew $*"; }
OS=Darwin
ok "macOS taps the aerospace cask" "$(pre_install_setup)" "brew tap nikitabobko/tap"
OS=Linux
ok "Linux needs no extra source" "$(pre_install_setup)" ""
OS=FreeBSD
ok "unknown OS is a no-op" "$(pre_install_setup)" ""

# register_platform_packages is what puts aerospace in the macOS manifest.
SYSTEM_PACKAGES=("git:git")
STOW_PACKAGES=(nvim)
OS=Darwin
register_platform_packages
ok "macOS registers the aerospace package" "${SYSTEM_PACKAGES[*]}" "git:git aerospace:nikitabobko/tap/aerospace"
ok "macOS registers the aerospace stow package" "${STOW_PACKAGES[*]}" "nvim aerospace"
SYSTEM_PACKAGES=("git:git")
STOW_PACKAGES=(nvim)
OS=FreeBSD
register_platform_packages
ok "unknown OS registers nothing extra" "${SYSTEM_PACKAGES[*]} / ${STOW_PACKAGES[*]}" "git:git / nvim"
STOW_PACKAGES=(nvim)
OS=Linux
register_platform_packages
ok "Linux registers the rtk stow package" "${STOW_PACKAGES[*]:0:2}" "nvim rtk"

# prepare_zsh runs against a live ~/.zshenv, so it must never destroy a divergent one.
exists() { [[ -e "$1" ]] && echo yes || echo no; }
REAL_HOME="$HOME"
SANDBOX_HOME="$(mktemp -d)"
trap 'rm -f "$FUNCS"; rm -rf "$SANDBOX_HOME"' EXIT
HOME="$SANDBOX_HOME"
printf 'machine local\n' >"$HOME/.zshenv"
prepare_zsh >/dev/null
ok "divergent .zshenv is kept as .pre-stow" "$(cat "$HOME/.zshenv.pre-stow")" "machine local"
ok "divergent .zshenv frees the stow target" "$(exists "$HOME/.zshenv")" "no"

rm -f "$HOME/.zshenv.pre-stow"
cp "$REPO/zsh/.zshenv" "$HOME/.zshenv"
prepare_zsh >/dev/null
ok "identical .zshenv is dropped outright" "$(exists "$HOME/.zshenv")/$(exists "$HOME/.zshenv.pre-stow")" "no/no"

ln -s "$REPO/zsh/.zshenv" "$HOME/.zshenv"
prepare_zsh >/dev/null
ok "already-stowed .zshenv is left alone" "$(readlink "$HOME/.zshenv")" "$REPO/zsh/.zshenv"

# prepare_rtk frees ~/.config/rtk/config.toml for stow on Linux only.
mkdir -p "$HOME/.config/rtk"
printf 'live rtk\n' >"$HOME/.config/rtk/config.toml"
OS=Darwin
prepare_rtk >/dev/null
ok "macOS leaves the rtk config alone" "$(cat "$HOME/.config/rtk/config.toml")" "live rtk"
OS=Linux
prepare_rtk >/dev/null
ok "divergent rtk config is kept as .pre-stow" "$(cat "$HOME/.config/rtk/config.toml.pre-stow")" "live rtk"
ok "divergent rtk config frees the stow target" "$(exists "$HOME/.config/rtk/config.toml")" "no"

rm -f "$HOME/.config/rtk/config.toml.pre-stow"
cp "$REPO/rtk/.config/rtk/config.toml" "$HOME/.config/rtk/config.toml"
prepare_rtk >/dev/null
ok "identical rtk config is dropped outright" "$(exists "$HOME/.config/rtk/config.toml")/$(exists "$HOME/.config/rtk/config.toml.pre-stow")" "no/no"

# codex leaves an empty real ~/.codex/AGENTS.md that blocks the tracked link.
mkdir -p "$HOME/.codex"
: >"$HOME/.codex/AGENTS.md"
prepare_codex >/dev/null
ok "divergent codex AGENTS.md is kept as .pre-stow" "$(exists "$HOME/.codex/AGENTS.md.pre-stow")" "yes"
ok "divergent codex AGENTS.md frees the stow target" "$(exists "$HOME/.codex/AGENTS.md")" "no"

# One missing key voids rtk's whole config, silently re-enabling every exclusion.
if [[ "$(uname -s)" == Linux ]] && command -v rtk >/dev/null; then
	mkdir -p "$SANDBOX_HOME/xdg/rtk"
	cp "$REPO/rtk/.config/rtk/config.toml" "$SANDBOX_HOME/xdg/rtk/"
	ok "tracked rtk config keeps git diff excluded" "$(XDG_CONFIG_HOME="$SANDBOX_HOME/xdg" rtk rewrite 'git diff')" ""
fi

# prepare_claude seeds settings.json as a copy and never clobbers the live one.
settings="$HOME/.claude/settings.json"
prepare_claude
ok "missing settings.json is copied in" "$(cmp -s "$settings" "$REPO/claude/.claude/settings.json" && echo same)" "same"

rm "$settings"
ln -s "$REPO/claude/.claude/settings.json" "$settings"
prepare_claude
ok "stowed settings.json symlink becomes a copy" "$([[ -L "$settings" ]] && echo link || echo file)" "file"

printf 'machine local\n' >"$settings"
prepare_claude
ok "existing settings.json is left alone" "$(cat "$settings")" "machine local"

prepare_agents
ok "prepare_agents leaves ~/.agents/skills a real dir" "$([[ -d "$HOME/.agents/skills" && ! -L "$HOME/.agents/skills" ]] && echo dir)" "dir"

codex_config="$HOME/.codex/config.toml"
prepare_codex
ok "missing codex config.toml is copied in" "$(cmp -s "$codex_config" "$REPO/codex/.codex/config.toml" && echo same)" "same"

printf 'machine local\n' >"$codex_config"
prepare_codex
ok "existing codex config.toml is left alone" "$(cat "$codex_config")" "machine local"

hooks="$HOME/.codex/hooks.json"
seed="$REPO/codex/.codex/hooks.json"
ok "missing codex hooks are seeded" "$(cmp -s "$hooks" "$seed" && echo same)" "same"
rm "$hooks"
ln -s "$seed" "$hooks"
prepare_codex
ok "old hooks link becomes a copy" "$([[ ! -L "$hooks" ]] && cmp -s "$hooks" "$seed" && echo same)" "same"
rm "$hooks"
ln -s "$HOME/other" "$hooks"
prepare_codex
ok "unrelated hooks link is left alone" "$(readlink "$hooks")" "$HOME/other"
rm "$hooks"

(
	DOTFILES_DIR="$HOME/old"
	mkdir -p "$DOTFILES_DIR/codex/.codex"
	cd "$DOTFILES_DIR"
	cp "$REPO/agent-plugins/codex/hooks/hooks.json" codex/.codex/hooks.json
	ln -s "$DOTFILES_DIR/codex/.codex/hooks.json" "$hooks"
	awk '/^\*\*Before pulling the hook migration/ { found=1 }
		found && /^```/ { if (block++) exit; next }
		block { print }' "$REPO/README.md" | bash
	cp "$seed" codex/.codex/hooks.json
	prepare_codex
	[[ ! -L "$hooks" ]]
	cmp "$hooks" "$REPO/agent-plugins/codex/hooks/hooks.json"
	cmp "$hooks" "$hooks".bak.*
)
ok "pre-pull detachment preserves the old hooks after a seed update" "$?" "0"
printf 'machine local\n' >"$hooks"
prepare_codex
ok "existing codex hooks are left alone" "$(cat "$hooks")" "machine local"

python3 - "$REPO" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys

repo = Path(sys.argv[1])
plugins = repo / "agent-plugins"
for agent, variable, filename in (("claude", "CLAUDE_CONFIG_DIR", "settings.json"),
                                  ("codex", "CODEX_HOME", "hooks.json")):
    seed = json.loads((repo / agent / f".{agent}" / filename).read_bytes())
    groups = json.loads((plugins / agent / "hooks/hooks.json").read_bytes())["hooks"]
    assert set(seed["hooks"]) == {"SessionStart", "PreToolUse"}
    assert "notify.py" not in json.dumps(seed)
    request = "Notification" if agent == "claude" else "PermissionRequest"
    assert set(groups) == {"UserPromptSubmit", "PostToolUse", request, "Stop", "SessionEnd"}
    assert all(len(event) == len(event[0]["hooks"]) == 1 for event in groups.values())
    local = {"type": "command", "command": "herdr-agent-state.sh"}
    custom = {"matcher": "custom", "hooks": groups["Stop"][0]["hooks"][:]}
    other_event = groups["SessionEnd"][0]["hooks"][0]
    seed["hooks"]["SessionStart"][0]["hooks"].append(local)
    seed["hooks"]["Stop"] = [{"hooks": [local, other_event]}, custom]
    groups["Stop"][0]["hooks"].extend([local, other_event])
    groups["Stop"].append(custom)
    path = Path.home() / agent / filename
    path.parent.mkdir()
    command = [sys.executable, str(plugins / "migrate_hooks.py"), agent]
    env = {**os.environ, variable: str(path.parent)}
    original = json.dumps({**seed, "hooks": {**seed["hooks"], **groups}}).encode()
    path.write_bytes(original)
    for _ in range(2):
        subprocess.run(command, env=env, check=True)
        assert json.loads(path.read_bytes()) == seed
        backup, = path.parent.glob("*.bak.*")
        assert backup.read_bytes() == original
        assert all(p.stat().st_mode & 0o077 == 0 for p in (path, backup))
        assert (Path.home() / f".{agent}" / filename).read_text() == "machine local\n"
    backup.unlink()
    path.write_text(json.dumps({"hooks": {**groups, "Stop": [{"hooks": {}}]}}))
    target = path.with_name("target")
    for symlink in (False, True):
        if symlink:
            path.unlink()
            target.write_bytes(original)
            path.symlink_to(target)
        before = path.read_bytes()
        result = subprocess.run(command, env=env, stderr=subprocess.PIPE)
        assert result.returncode and path.is_symlink() == symlink and path.read_bytes() == before
        assert not list(path.parent.glob("*.bak.*"))
PY
ok "both plugins migrate only legacy hooks and reject unsafe files" "$?" "0"

mkdir -p "$HOME/.config/herdr"
herdr_config="$HOME/.config/herdr/config.toml"
printf 'machine local\n' >"$herdr_config"
unfolded_packages="$(
	set -- check
	source "$FUNCS"
	DOTFILES_DIR="$REPO"
	stow() {
		[[ " $* " != *" --no-folding "* ]] || echo "${!#}"
	}
	stow_packages
)"
for pkg in tuicr herdr; do
	ok "installer stows $pkg without folding its config directory" \
		"$(printf '%s\n' "$unfolded_packages" | grep -Fxc "$pkg")" "1"
done
ok "divergent Herdr config is kept as .pre-stow" "$(cat "$herdr_config.pre-stow")" "machine local"
ok "divergent Herdr config frees the stow target" "$(exists "$herdr_config")" "no"
HOME="$REAL_HOME"

echo
echo "passed=$pass failed=$fail"
[[ $fail -eq 0 ]]
