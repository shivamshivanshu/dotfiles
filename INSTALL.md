# Installing the dotfiles

[New machine](#new-machine) · [Updating](#updating) · [Agent hooks](#install-agent-hooks) · [Stow conflicts](#managing-symlinks-manually) · [Usage](README.md)

## New machine

Already using these dotfiles? [Check the upgrade steps](#updating) before pulling.

Use Git and Homebrew on macOS, or Git, DNF and `sudo` on Linux. On other Linux
distributions, install dependencies manually and use `link`. Check the
[Linux prerequisites](#linux-prerequisites) first, especially on EL9 and Ubuntu.
Install Python 3.14+ with curses for the monitor and agent hooks. Install Claude Code and
Codex separately if you use them. [Review how existing files are handled](#existing-files)
before installing on a configured machine.

```bash
git clone https://github.com/shivamshivanshu/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install_dotfiles.sh auto
```

Keep the checkout in place. [GNU Stow](https://www.gnu.org/software/stow/)
links files in your home directory back to it. After installation, connect your
[shell startup files](#shell-startup-hook) and open a new terminal.

**Install the Claude Code and Codex plugins separately.** The installer
sets up the tmux monitor through TPM. For live agent status and alerts,
[add `monitor-hooks`](#install-agent-hooks) to each CLI you use on every host
where it runs, including SSH hosts.

### Installer commands

Run `./install_dotfiles.sh` with one of these arguments from the checkout.

| Argument | What it does |
| --- | --- |
| `auto` | Install dependencies, run `link`, install TPM and its plugins plus zsh-autosuggestions, then run `check`. |
| `link` | Create local config copies, restow all packages and enable this repo’s Git hooks. Requires GNU Stow. |
| `manual` | Print the dependency list without installing anything. |
| `check` | Check commands and minimum versions against that list. |
| `update` | Update crates.io tools using stable Rust and update Homebrew WezTerm on macOS. |

`auto` selects `brew` or `dnf` by OS. It bootstraps rustup if Cargo is missing
and installs Cargo and Go tools under `~/.local`. If a system dependency fails,
fix the problem and rerun `auto`. The linking step runs after package installation.

For a manual install, use `manual`, install the listed dependencies, then run
`link` and `check`. Clone TPM to `~/.tmux/plugins/tpm` and zsh-autosuggestions to
`~/.zsh/zsh-autosuggestions`. Press `Ctrl-A I` in tmux to install the plugins.

## Shell startup hook

The installer never edits `~/.zshrc` or `~/.bashrc`. On any machine whose rc
files do not already source the `.user` files (e.g. a new Mac or a personal
Linux box), add `source ~/.zshrc.user` to `~/.zshrc` and
`source ~/.bashrc.user` to `~/.bashrc`. Login bash (macOS terminals, tmux
panes) reads the first of `~/.bash_profile`, `~/.bash_login`, `~/.profile`
instead, so make that one source `~/.bashrc`.
DevEnv (managed work boxes) rc files already source both and are rewritten
on every login, so do not edit them there.

## Updating

**Before pulling the hook migration**, if `~/.codex/hooks.json` is a symlink,
stop Codex and Herdr and run this from the stowed checkout even for a clean tree.
Pulling first would change the live hooks through the link. Stop on any error.

```bash
(
  set -eu
  hooks="$HOME/.codex/hooks.json"
  [[ -L "$hooks" && "$hooks" -ef codex/.codex/hooks.json ]] || exit 1
  backup=$(mktemp "$hooks.bak.XXXXXX")
  cat "$hooks" >"$backup"
  echo "Saved $backup"
  copy=$(mktemp "$hooks.XXXXXX")
  cat "$backup" >"$copy"
  cmp "$hooks" "$backup"
  mv "$copy" "$hooks"
  cmp "$hooks" "$backup"
)
```

Review `git diff HEAD -- codex/.codex/hooks.json` and reconcile any tracked edits
before pulling. Keep machine-local entries such as Herdr in the detached copy.

Once the hooks file is a regular file or absent, run these from the checkout.

```bash
git pull
./install_dotfiles.sh link
./install_dotfiles.sh check
```

- Run `auto` for missing dependencies or see [Linux prerequisites](#linux-prerequisites)
  for older packages.
- Compare the [local copies](#existing-files) with the tracked files and merge
  changes by hand. New and deleted files need `link`. Edits to linked files
  are already visible on disk.
- For a new tmux plugin, reload with `Ctrl-A r` and install with `Ctrl-A I`.
  [Migrate old notification hooks](#install-agent-hooks) on each host.

## tmux agent monitor

[`tmux-agent-monitor`](https://github.com/shivamshivanshu/tmux-agent-monitor)
provides the agent panel. It requires Python 3.14+ with curses. The shared
shell config exports `TMUX_AGENT_MONITOR_PYTHON="$HOME/.local/bin/python3.14"`
if that file is executable and the variable is unset. An empty value or
no override selects `python3` on PATH.

To choose another interpreter, export `TMUX_AGENT_MONITOR_PYTHON` as one
executable name or an absolute path before starting tmux and your agents.
For a running server,
[refresh its environment](https://github.com/shivamshivanshu/tmux-agent-monitor/blob/main/INSTALL.md#choosing-python)
and restart agents from an updated shell.

`./install_dotfiles.sh auto` installs the plugin through TPM. On an existing
setup, press `Ctrl-A r` to reload, then `Ctrl-A I` to install missing plugins.

TPM clones `shivamshivanshu/tmux-agent-monitor` from GitHub into
`~/.tmux/plugins/tmux-agent-monitor`. The hooks run the monitor from that
checkout. Each agent can load its hook definitions from the checkout or
from a separate GitHub marketplace. Choose one source per agent on each host.

To update an existing checkout, press `Ctrl-A U`, select
`tmux-agent-monitor` and reload with `Ctrl-A r`. Press `Ctrl-A B` to toggle
the [session panel](README.md#tmux). Press `a` in the list to toggle the
attention filter.

The supplied config loads the monitor after tmux-resurrect and sets
`@agent-monitor-resurrect on`. This briefly hides the panel during
Continuum saves and the standard `Ctrl-A Ctrl-S` save. Check that both
use `agent-monitor-resurrect`.

```bash
tmux show -gv @resurrect-save-script-path
tmux list-keys -T prefix | grep -E '[[:space:]]C-s[[:space:]]'
```

Calling the upstream save script directly bypasses protection. Custom
bindings stay in place. Close the panel yourself before using a save path
that bypasses the monitor. Existing backups remain unchanged.

### Install agent hooks

The monitor discovers processes on its own. Install the `monitor-hooks`
plugin in **both Claude Code and Codex** if you use both. Repeat this on
the Mac and each SSH host to get RUN, WAIT, DONE and desktop alerts.
Without status events, a newly discovered agent stays IDLE. Only an
explicit preview reads terminal text.

<details>
<summary>Upgrading from the old dotfiles hooks</summary>

[Detach a linked Codex hooks file before pulling](#updating). Remove the old
plugin and its marketplace for each agent that used it before installing its
replacement. The marketplace directory no longer exists, and a leftover entry
makes `codex plugin marketplace list` fail.

```bash
claude plugin uninstall --keep-data tmux-notify@dotfiles
claude plugin marketplace remove dotfiles
codex plugin remove tmux-notify@dotfiles
codex plugin marketplace remove dotfiles
```

Remove any direct calls to `~/.claude/hooks/notify.py` from Claude's
`settings.json` and Codex's `hooks.json`. Keep session startup, rtk and Herdr
entries. Remove any old `TMUX_AGENT_MONITOR_DIR` export from startup files
and run `unset TMUX_AGENT_MONITOR_DIR` in shells launching agents so their
hooks use the same TPM checkout as tmux.

</details>

For a fresh install using the local TPM checkout, run the commands for
each agent you use. For a GitHub marketplace, replace the first line with
`source_repo=shivamshivanshu/tmux-agent-monitor`.

```bash
source_repo="$HOME/.tmux/plugins/tmux-agent-monitor"

# Claude Code
claude plugin marketplace add "$source_repo"
claude plugin install monitor-hooks@tmux-agent-monitor

# Codex
codex plugin marketplace add "$source_repo"
codex plugin add monitor-hooks@tmux-agent-monitor
```

### Update agent hooks

Update TPM first with `Ctrl-A U` or the command below, then reload tmux
with `Ctrl-A r`. A local marketplace can report “latest” while the checkout
is still on an older version.

```bash
git -C "$HOME/.tmux/plugins/tmux-agent-monitor" pull --ff-only origin main
```

Check each agent's source with `claude plugin marketplace list` or
`codex plugin marketplace list`. Follow the matching instructions per agent.

**Local TPM checkout** (used by Claude on `sshivans-mucs`). Claude reads the
updated folder on restart. Refresh the cached Codex copy with
`codex plugin add monitor-hooks@tmux-agent-monitor`.

**GitHub marketplace** (such as on the Mac). Refresh each marketplace
and its installed plugin.

```bash
claude plugin marketplace update tmux-agent-monitor &&
  claude plugin update monitor-hooks@tmux-agent-monitor --scope user

codex plugin marketplace upgrade tmux-agent-monitor &&
  codex plugin add monitor-hooks@tmux-agent-monitor
```

### Verify agent hooks

After installation or an update, restart the agents. Check
`claude plugin details monitor-hooks@tmux-agent-monitor` for nine Claude
hooks and review the seven Codex commands in `/hooks` before trusting them.
Both sets include `Interrupt` in version 1.1.0. Trust is local to each host.
See the [hook event reference](https://github.com/shivamshivanshu/tmux-agent-monitor#agent-hooks).

### Optional monitor features

**Chat resume** is on through `@agent-monitor-resume auto`. After enabling
it on a running server, reload tmux, submit a prompt in each open chat and
see the [chat resume guide](https://github.com/shivamshivanshu/tmux-agent-monitor/blob/main/INSTALL.md#resuming-saved-chats).
This requires the agent hooks and stores exact chat IDs and working
directories locally. Continuum turns off its autosave and startup restore
when another tmux server is running. To pick a chat by hand instead, save a
snapshot as below, then use `Ctrl-A G`, followed by `r`.

```bash
~/.tmux/plugins/tmux-agent-monitor/bin/agent-monitor resume save
```

### WezTerm agent notifications

**Publisher support** — WezTerm with [Agent Desk](https://github.com/shivamshivanshu/wezterm-agent-desk)
is supported. Other terminal integrations are TBD. The tmux sidebar works
independently of the publisher.

Install WezTerm and Agent Desk on the Mac only. Both tmux hosts need
the current TPM monitor, [agent hooks](#install-agent-hooks) and
Python 3.14+ with curses. On each existing
host, from the updated dotfiles checkout, run

```bash
stow --restow -t "$HOME" tmux
git -C "$HOME/.tmux/plugins/tmux-agent-monitor" pull --ff-only origin main
```

Reload tmux with `Ctrl-A r` and [refresh the hooks](#update-agent-hooks)
for the configured marketplace. On the Mac, restow `wezterm` too and press
`Ctrl-M r`. The [Agent Desk module](wezterm/.config/wezterm/plugins/agent_desk.lua)
loads the GitHub plugin. In WezTerm, open **Open project or connection**
from `Ctrl-M o` and choose **SSH mucs**, or run `ssh sshivans@sshivans-mucs`
in a separate tab outside local tmux. Attach to remote tmux as usual.
Mosh strips OSC 1337 and OSC 9. Reattach the same server over plain SSH.

The [attachment helper](tmux/.config/tmux/wezterm-agents.py) runs after
TPM, attach and detach. It matches a local WezTerm GUI process and pane
tty. On `sshivans-mucs` it also accepts SSH clients that report WezTerm.
The terminal report identifies the application but does not authenticate
it. If the terminal does not identify itself within two seconds, the
helper skips the SSH client. Use this rule only for trusted SSH clients.
Other hosts and standalone mux servers can opt in manually.

Eligible clients receive the OSC 1337 detail feed. One per server gets
OSC 9 alerts for new input and approval requests. Existing requests are
silent. The current recipient keeps priority. If it detaches, the helper
tries the oldest remaining eligible attachment first. The automatic
opt-in assumes only the updated monitor hooks or no hooks send alerts.
Remove old notifiers before enabling this setup.

For manual opt-in on a trusted attachment, run inside that tmux client

```bash
am="$HOME/.tmux/plugins/tmux-agent-monitor/bin/agent-monitor"
"$am" wezterm detail && "$am" alerts on --confirm-hooks
```

Manual consent ends on detach or reload. To stop automatic enrollment,
export `TMUX_AGENT_DESK_AUTO=0` before starting tmux. On a running server
use `tmux set-environment -g TMUX_AGENT_DESK_AUTO 0` and reload. Otherwise
an attach, detach or reload may re-enable the feed. After the monitor takes
over, native hook alerts stay silent even with no recipient. Use
`"$am" alerts restore-hooks` to return alerts to the native hooks.
See [delivery limits](https://github.com/shivamshivanshu/tmux-agent-monitor/blob/main/docs/wezterm.md).

## Optional Herdr TUI

The installer links only `config.toml`. Install Herdr separately if you use it.
For Ctrl-h/j/k/l across Neovim and Herdr panes, ensure `jq` is on PATH,
start Neovim once so Lazy installs the backend, then link the plugin on each host.

```bash
herdr plugin link "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy/smart-splits-backend-herdr" --enabled
```

Use `Ctrl-a ?` for bindings, `Ctrl-a [` for copy mode and `Ctrl-a E` to edit scrollback.

## Linux prerequisites

The installer checks for Neovim 0.12+ and tmux 3.7+. If distro packages are
older, build [Neovim](#build-from-source) and [tmux](CLAUDE.md#tmux-from-source-linux)
under `~/.local`. Put `~/.local/bin` before system directories on `PATH`.

- On Rocky or AlmaLinux 9, enable EPEL for `stow` and `fzf` with
  `sudo dnf install epel-release`.
- Add [WezTerm’s package repository](https://wezterm.org/install/linux.html)
  if the distro lacks WezTerm. Alacritty only has a config here.

### Build from source

For Neovim, install CMake, gettext and a C compiler. Check the upstream
`BUILD.md` for additional dependencies.

```bash
git clone --depth 1 --branch v0.13.0 https://github.com/neovim/neovim ~/src/neovim   # any tag >= v0.12.0
cd ~/src/neovim
make distclean   # only when rebuilding an existing tree
make CMAKE_BUILD_TYPE=Release \
     CMAKE_INSTALL_PREFIX="$HOME/.local" \
     CMAKE_EXTRA_FLAGS="-DUSE_BUNDLED=ON"
make install
nvim --version | head -1
```

## Existing files

`link` creates `~/.config` and `~/.local/bin` as real directories. It sets
`~/.ssh` and `~/.ssh/sockets` to mode 700.

| Existing file | What `link` does |
| --- | --- |
| `~/.ssh/config`, `~/.zshenv`, `~/.codex/AGENTS.md`, `~/.config/herdr/config.toml`, `~/.config/rtk/config.toml` (Linux) | Moves a differing regular file to `<name>.pre-stow`. Removes an identical one before linking. |
| `~/.claude/settings.json` | Keeps a regular file. Replaces a symlink or missing file with a copy. |
| `~/.codex/config.toml`, `~/.codex/hooks.json` | Copies missing files. Detaches a hooks symlink to the tracked file, preserving its current contents. |
| Other files at Stow targets | Stops at the conflicting package. Earlier packages stay linked. [Resolve the conflict](#managing-symlinks-manually) and rerun `link`. |

Review `.pre-stow` backups. Move machine-specific SSH hosts into
`~/.ssh/config.local`, which the tracked SSH config includes first.
Claude Code and Codex write local settings and trust decisions at runtime.
Review differences locally, for example with
`diff ~/.claude/settings.json claude/.claude/settings.json`. Keep trust decisions
on the machine where you made them.

## Managing symlinks manually

Run from the repo root, and only for plain packages (nvim, tmux, git,
wezterm, …). `agents`, `claude`, `codex`, `herdr`, `rtk`, `ssh`, `tuicr` and `zsh` need
`link`'s flags or pre-stow handling. Bare `stow claude` or `stow codex` would link the seeds. Run
`link` once first, or `mkdir -p ~/.config ~/.local/bin`, so Stow does not fold
those directories into the repo.

```bash
stow -t ~ nvim tmux git                # install
stow -Rt ~ nvim                        # restow (after adding or deleting files)
stow -Dt ~ nvim                        # uninstall
stow -nvt ~ nvim                       # dry-run + verbose
```

For tuicr alone, merge any settings you want to keep from an existing regular
`~/.config/tuicr/config.toml` into the tracked file and move the old file aside.
Then run `stow --no-folding -t ~ tuicr` to link only `config.toml`.

If an existing file blocks Stow, move it aside, rerun `link` and merge any
local changes you want to keep. Use `stow --adopt` only if you intend to
overwrite the tracked file with the machine’s copy. Review `git diff` afterwards.

## Migrating shared skills

On hosts stowed before shared skills moved to `agents/`, remove the old
per-file skill directories, restow and inspect dangling links. Run this from
the repository root after pulling.

```bash
for skill in claude/.claude/skills/*; do
  [[ -L $skill && -d $skill ]] || continue
  old="$HOME/.claude/skills/${skill##*/}"
  if [[ -d $old && ! -L $old && -L $old/SKILL.md &&
        $old/SKILL.md -ef $skill/SKILL.md && "$(ls -A "$old")" == SKILL.md ]]; then
    unlink "$old/SKILL.md" && rmdir "$old"
  fi
done
./install_dotfiles.sh link
find ~/.claude ~/.codex ~/.agents -maxdepth 3 -type l ! -exec test -e {} \; -print
```

## Layout

`STOW_PACKAGES` and `register_platform_packages()` in [the installer](install_dotfiles.sh)
select packages for each OS. `→` marks a link and `⇒` a local copy.

```
nvim/.config/nvim/...            → ~/.config/nvim/...
alacritty/.config/alacritty/...  → ~/.config/alacritty/...
wezterm/.config/wezterm/...      → ~/.config/wezterm/...
tmux/.tmux.conf                  → ~/.tmux.conf
git/.gitconfig                   → ~/.gitconfig
dnf/.config/dnf/dnf.conf         → ~/.config/dnf/dnf.conf  (Fedora only)
aerospace/.config/aerospace/     → ~/.config/aerospace/  (macOS only, i3-style tiling WM)
bash/.bashrc.user                → ~/.bashrc.user
bash/.bashrc.d/                  → ~/.bashrc.d/
zsh/.zshenv                      → ~/.zshenv
zsh/.zshrc.user                  → ~/.zshrc.user
zsh/.zshrc.d/                    → ~/.zshrc.d/
shell/.config/shell/             → ~/.config/shell/
scripts/.local/bin/              → ~/.local/bin/  (cheatsheet.py — keybind cheatsheet)
ssh/.ssh/config                  → ~/.ssh/config  (work/machine hosts: untracked ~/.ssh/config.local)
agents/.agents/AGENTS.md         → ~/.agents/AGENTS.md  (global rules shared by Claude Code and codex)
agents/.agents/skills/<name>/    → ~/.agents/skills/<name>/  (shared skills, one dir link each)
claude/.claude/CLAUDE.md         → ~/.claude/CLAUDE.md
claude/.claude/skills/           → ~/.claude/skills/
claude/.claude/agents/           → ~/.claude/agents/
claude/.claude/output-styles/    → ~/.claude/output-styles/
claude/.claude/commands/         → ~/.claude/commands/
claude/.claude/hooks/            → ~/.claude/hooks/
claude/.claude/keybindings.json  → ~/.claude/keybindings.json
claude/.claude/settings.json     ⇒ ~/.claude/settings.json (copied, not linked)
codex/.codex/AGENTS.md           → ~/.codex/AGENTS.md  (link to agents/.agents/AGENTS.md)
codex/.codex/hooks.json          ⇒ ~/.codex/hooks.json  (seed, copied only when missing)
codex/.codex/config.toml         ⇒ ~/.codex/config.toml (seed, copied only when missing)
herdr/.config/herdr/config.toml  → ~/.config/herdr/config.toml  (optional Herdr TUI)
rtk/.config/rtk/config.toml      → ~/.config/rtk/config.toml  (Linux only; macOS rtk reads Application Support)
tuicr/.config/tuicr/config.toml   → ~/.config/tuicr/config.toml
```

`claude`, `codex`, `herdr`, `rtk`, `ssh` and `tuicr` are stowed with `--no-folding`, so
`~/.claude`, `~/.codex`, `~/.config/herdr`, `~/.config/rtk`, `~/.ssh`, `~/.config/tuicr` and every
directory under them stay real (credentials, sessions, keys) and each tracked
file other than the seeds above is linked individually, except the tracked dir symlinks
`claude/.claude/skills/<shared>`, each linked as one.
