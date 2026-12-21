# Dotfiles ~ Shivam

Managed with [GNU Stow](https://www.gnu.org/software/stow/). Each package
directory mirrors where its files land in `$HOME`. `STOW_PACKAGES` in
`install_dotfiles.sh` lists the cross-platform packages, and
`register_platform_packages()` adds the platform-only ones marked in Layout
(`dnf` keys on `/etc/fedora-release`, so EL/Rocky do not get it). `tests/` and
`.githooks/` are not packages. `agent-plugins/` holds two optional local marketplaces.

## Layout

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

`settings.json` is tracked, but Claude Code rewrites it at runtime, so `link`
copies it into place only when `~/.claude/settings.json` is missing (or is a
leftover symlink) and never overwrites it. Machine-local edits live in that
copy — Claude Code has no user-level `settings.local.json`. Sync repo changes
by hand, including when Claude Code ran before the first install:
`diff ~/.claude/settings.json claude/.claude/settings.json`.

## Cheatsheet

`cheatsheet` (an interactive-shell alias for `cheatsheet.py`) regenerates
`~/.cache/cheatsheet.html` from the live configs and prints its `file://` URL.
For a live server that runs until stopped (or reboot):

```bash
cheatsheet --serve --port 36969 >/dev/null 2>&1 & disown   # start, detached
lsof -i :36969                                             # what's on the port
kill $(lsof -ti :36969)                                    # stop; rerun start to restart
```

It binds `127.0.0.1`; from another machine, `ssh -L 36969:localhost:36969 <host>`.

## Install

Prerequisites: `git`, Homebrew on macOS, or DNF and `sudo` on Linux (including
Rocky). Claude Code and the Codex CLI are installed separately.

```bash
git clone https://github.com/shivamshivanshu/dotfiles.git ~/dotfiles   # any location works
cd ~/dotfiles

./install_dotfiles.sh auto     # or: auto brew on macOS / auto dnf on Linux
./install_dotfiles.sh link     # link only, no package installs
./install_dotfiles.sh manual   # print the dependency manifest
./install_dotfiles.sh check    # verify the manifest's commands and minimum versions
./install_dotfiles.sh update   # update crates.io tools with stable Rust and Homebrew WezTerm
```

- `auto` installs the manifest's system packages, bootstraps rustup when
  `cargo` is missing, installs the cargo and go tools into `~/.local`, runs
  everything `link` does, clones TPM (installing the tmux plugins) and
  zsh-autosuggestions, then runs `check`. System packages go first, so a
  failure there leaves nothing linked; fix it and rerun `auto`, which skips
  whatever is already installed.
- `link` creates `~/.config`, `~/.local/bin` (so Stow never folds them into
  the repo) and `~/.ssh/sockets` (with `~/.ssh`, mode 700), seeds
  Claude's `settings.json` and Codex's `config.toml` and `hooks.json`, moves a divergent real `~/.ssh/config`,
  `~/.zshenv`, `~/.codex/AGENTS.md`, `~/.config/herdr/config.toml` or (Linux)
  `~/.config/rtk/config.toml` to `<name>.pre-stow` (an identical one is deleted), stows every
  package, and enables the git hooks. Any other pre-existing real target
  (e.g. a stock `~/.gitconfig`) aborts the whole run at that package —
  earlier packages stay linked; clear it (see
  [Managing symlinks manually](#managing-symlinks-manually)) and rerun.
- Without `auto`, install what `manual` lists (`check` verifies exactly that
  list), plus TPM (`prefix I` once cloned) and zsh-autosuggestions. Neither
  mode installs `python3` (the Claude hooks). Alacritty is unused (WezTerm is
  the terminal); only its config is linked.
- After a `.pre-stow` move, carry over what you still need: work hosts from
  `~/.ssh/config.pre-stow` go into `~/.ssh/config.local` (optional; the
  tracked `config` `Include`s it first), and review `~/.zshenv.pre-stow`,
  `~/.config/herdr/config.toml.pre-stow` and (Linux) `~/.config/rtk/config.toml.pre-stow`.

### Optional tmux notifications

Upgrading a host with a linked `~/.codex/hooks.json`? [Detach it before pulling](#updating).

tmux loads `agent-monitor.tmux` (Python 3.9+) after TPM. It uses the first existing directory
of `~/.tmux/plugins/tmux-agent-monitor` and `~/shivam/tmux-agent-monitor`. To
use another checkout, export `TMUX_AGENT_MONITOR_DIR` as an absolute path
before starting the tmux server and agents. Setting it disables fallback.
With no checkout you get the plain theme and no agent alerts. With a checkout
but no agent hooks, the monitor still reads pane screens.

**Use one registration per agent.** For a fresh install, follow the monitor
README for `monitor-hooks@tmux-agent-monitor`. If `tmux-notify@dotfiles` or
user hooks already call the stowed `~/.claude/hooks/notify.py`, keep them.
The script forwards to `bin/agent-monitor-hook` in the same checkout. Enabling
both plugins would duplicate events and toasts.

For hosts using the dotfiles compatibility plugins, these are the installation
commands from this repo after `link` or `auto`. Skip already installed plugins.

```bash
claude plugin marketplace add "$PWD/agent-plugins"
claude plugin install tmux-notify@dotfiles

codex plugin marketplace add "$PWD/agent-plugins"
codex plugin add tmux-notify@dotfiles
```

Check `claude plugin details tmux-notify@dotfiles` and Codex `/hooks` in a new
session. Look for five plugin hooks per agent — `UserPromptSubmit`, `PostToolUse`,
`Stop`, `SessionEnd` and either Claude `Notification` or Codex `PermissionRequest`.
Review and trust Codex hooks in `/hooks` before removing old registrations.

On upgrades only, once the corresponding plugin is active, close the agent and
remove its duplicate user hooks. If discovery or trust failed, keep that agent's
old hooks. Each command backs up the original file beside it before changing it.

```bash
python3 agent-plugins/migrate_hooks.py claude  # ${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json
python3 agent-plugins/migrate_hooks.py codex   # ${CODEX_HOME:-~/.codex}/hooks.json
```

Restart and check for one notification hook per event. Review changed user
hooks in Codex `/hooks` again. Session startup, rtk and local Herdr registrations
stay in the user files. Changes to `notify.py` apply immediately. For local hook
edits, use `/reload-plugins` in Claude or start a new session. If the plugin version
changed, run `claude plugin update tmux-notify@dotfiles` and restart. In Codex,
run `codex plugin add tmux-notify@dotfiles` again, restart and check `/hooks`.

### Optional Herdr TUI

The installer links only `config.toml`. Install Herdr separately if you use it.
For Ctrl-h/j/k/l across Neovim and Herdr panes, ensure `jq` is on PATH,
start Neovim once so Lazy installs the backend, then link the plugin on each host.

```bash
herdr plugin link "${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy/smart-splits-backend-herdr" --enabled
```

Use `Ctrl-a ?` for bindings, `Ctrl-a [` for copy mode and `Ctrl-a E` to edit scrollback.

### Linux: nvim, tmux, stow, fzf, wezterm

`auto` stops at the first package still missing or too old after installing
it, and `check` enforces nvim ≥ 0.12.0 and tmux ≥ 3.7.0 (`MIN_NVIM_VERSION`,
`MIN_TMUX_VERSION`). Distro repos lag (EL9: neovim 0.8.0 (EPEL), tmux 3.2a
(3.5a on DevEnv); Ubuntu 24.04: neovim 0.9.5, tmux 3.4), so on those hosts
first:
- build nvim ([below](#build-from-source)) and tmux (repo-root `CLAUDE.md`,
  "tmux from source") into `~/.local`, whose `bin` precedes the system dirs
  on PATH (the installer prepends it too);
- EL9: enable EPEL for `stow` and `fzf` (`sudo dnf install epel-release` on
  Rocky/Alma);
- add WezTerm's own package repo
  ([wezterm.org/install/linux](https://wezterm.org/install/linux.html)) —
  `wezterm` is in the manifest on every OS, and the EL9 and Ubuntu repos lack
  it.

### Shell startup hook

The installer never edits `~/.zshrc` or `~/.bashrc`. On any machine whose rc
files do not already source the `.user` files (e.g. a new Mac or a personal
Linux box), add `source ~/.zshrc.user` to `~/.zshrc` and
`source ~/.bashrc.user` to `~/.bashrc`. Login bash (macOS terminals, tmux
panes) reads the first of `~/.bash_profile`, `~/.bash_login`, `~/.profile`
instead, so make that one source `~/.bashrc`.
DevEnv (managed work boxes) rc files already source both and are rewritten
on every login, so do not edit them there.

### Updating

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
After pulling and linking, [check the notification hooks](#optional-tmux-notifications)
before removing duplicates.

After `git pull`, rerun `./install_dotfiles.sh link`, then `check`. If
`check` reports something missing or too old, rerun `auto` (a too-old nvim or
tmux on EL9/Ubuntu needs a source build instead, as in the Linux
subsection). Compare changes to Claude and Codex seeds against the live copies
and sync by hand. If tmux.conf gained a `@plugin`, press
`prefix I` (or rerun `auto`). Edits to already-linked files are live without
any of this.

## Development

`auto` and `link` set `core.hooksPath` to `.githooks` (undo:
`git config --unset core.hooksPath`). Its pre-commit hook runs `stylua` on
staged `*.lua` files and `shfmt -w` on staged `*.sh`, `*.bash`,
`.bashrc*` and `.githooks/*` files. It checks `*.zsh`, `.zshrc*` and
`.zshenv` files with `zsh -n`. It
formats the working-tree copy, so a partially staged file gets its unstaged
hunks formatted too — re-stage with `git add -p`. If it reformats anything it
aborts the commit: review, `git add`, commit again. A missing `stylua`,
`shfmt` or `zsh` fails every commit that touches the corresponding files.

Neovim and the Git hook use StyLua from `PATH`. If an existing Neovim setup
has a Mason copy, run `:MasonUninstall stylua` once to remove it.

Installer regression test (stubs brew/cargo/go/sudo):
`tests/install_functions_test.sh`.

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

If Stow complains that a target already exists as a real file, either back it
up and remove it, or use `stow --adopt` to absorb it into the repo. `--adopt`
overwrites the tracked file with the machine's copy: check `git diff`, and
`git checkout -- <file>` to keep the repo version.

## Claude Code

Personal, project-agnostic skills, auto-discovered from `~/.claude/skills/`.
Keep these **free of work-internal names** — nothing internal (hostnames,
systems, ticket prefixes) goes here.

`~/.claude/CLAUDE.md` imports `~/.agents/AGENTS.md` (shared with codex), so it is always loaded.

Shared skills live in `agents/.agents/skills/`, which codex scans natively; Claude sees each
through a tracked relative symlink in `claude/.claude/skills/`. To add a shared skill, create
`agents/.agents/skills/<name>/SKILL.md` and
`ln -s ../../../agents/.agents/skills/<name> claude/.claude/skills/<name>`, then `link`.

| Skill | Category | Harness | Triggers on |
|-------|----------|---------|-------------|
| `autonomous-mode` | preferences | shared | "autonomous mode" / "kick off autonomous" / yes to its offer — unattended run of an approved plan |
| `git` | preferences | shared | commit / amend / rebase / worktree / review |
| `rtk` | preferences | shared | rtk proxy — token savings, gain / discover / bypass |
| `codebase-recon` | preferences | shared | understand / trace unfamiliar code before changing |
| `cpp` | insights | shared | writing / reviewing C++ |
| `cpp-build` | insights | shared | building / testing / debugging C++ |
| `bazel` | insights | shared | worktree create/remove, orphan sweep, host estimate |
| `kira` | insights | shared | Kira tickets, workflows, blockers, branch history in a Git-native Kira repo |
| `tuicr` | insights | shared | "I left reviews in tuicr" — pick up comments, mark done after asking, clear stale sessions |
| `python` | insights | shared | writing / testing Python |
| `perf-investigation` | insights | shared | latency / throughput / CPU profiling |
| `concurrency` | insights | shared | multithread / lock-free / memory ordering |
| `delegation` | meta | shared | before spawning any subagent, named agent or scripted fan-out |
| `agent-team` | meta | shared | sizeable, separable implementation — dependency-tree delegation across subagents |
| `fan-n` | meta | shared | one sample isn't trustworthy — fan N agents over the same prompt, fan-in ranks consensus |
| `stochastic-consensus` | meta | shared | open problem exploration — independent solutions ranked, then cross-examined in debate rounds |
| `design-doc` | meta | shared | writing a design doc / RFC / ADR — structure and tradeoff discipline |
| `doc-reviewer` | meta | shared | plan / design doc written — multi-agent review, Q&A loop, audit |
| `session-insight` | meta | claude | `/wrap` insight step, or an explicit retro request |
| `teacher` | meta | shared | `/wrap` teacher step, or an explicit ask to learn from finished work |
| `handoff` | meta | shared | `/handoff [name]` or `/wrap` with unfinished work — save a resumable context handoff |
| `wip` | meta | shared | `/wip` (codex: `$wip`), user-invoked only — summarise uncommitted work, write a crash-safe checkpoint |

**Agents** (`agents/`): `simple-implementer` (simple well-specified subtasks,
inherits the session model) and `verifier` (build / test / regression, reports
PASS/FAIL with evidence).

**Output styles** (`output-styles/`, named by their `name:` field):
`Teaching` — example-led explanations with mechanism traces, for deep-dives
rather than routine work. `Recall` (`recall.md`) — active recall: Claude
builds the scaffolding and hands over the deciding code, for upskilling rather
than shipping. Neither is the default; opt in with `/output-style Recall`
(not `learning`, which is Claude Code's built-in Learning style).

**Commands** (`commands/`): `/wrap` closes a session (optional handoff, then
session-insight and teacher).

**Hooks** — Claude's `settings.json` and Codex's `hooks.json` register
`rtk hook` on Bash PreToolUse and `session_start.py`. The latter provisions
the dated scratchpad and surfaces handoffs, `/wip` checkpoints and output
styles. The [optional hooks](#optional-tmux-notifications) send events to
tmux-agent-monitor, which tracks each pane and raises WezTerm toasts on
approval or input requests. Codex passes `--agent codex` (notes in `~/codex_notes`).
Review Codex hooks via `/hooks` after installation or changes, even without the plugin.

**One-time migration** (a host stowed before skills moved to `agents/`, e.g. after a pull):
remove the old per-file skill dirs, then restow and drop dangling links:

```bash
for s in bazel codebase-recon concurrency cpp cpp-build design-doc git handoff perf-investigation python rtk teacher delegation fan-n stochastic-consensus agent-team doc-reviewer autonomous-mode; do d="$HOME/.claude/skills/$s"; [[ -d $d && ! -L $d && -L $d/SKILL.md && "$(ls -A "$d")" == SKILL.md ]] && rm "$d/SKILL.md" && rmdir "$d"; done
./install_dotfiles.sh link
find ~/.claude ~/.codex ~/.agents -maxdepth 3 -type l ! -exec test -e {} \; -print   # remove what it lists
```

## Shell

zsh and bash both source modular config from `.{z,b}shrc.d/`. Order-dependent
setup (prompt, fzf, zoxide, direnv, autosuggestions, atuin) lives in a single
`config.{zsh,sh}`; history options stay per shell. Cross-shell code (aliases,
fzf helpers, worktree helpers) lives in `shell/.config/shell/`, sourced by
both.

### Tools

All installed by `auto`.

| Tool | Purpose | zsh | bash |
|------|---------|-----|------|
| [atuin](https://github.com/atuinsh/atuin) | SQLite-backed history with fuzzy search | ✓ | — |
| [fzf](https://github.com/junegunn/fzf) | Fuzzy file / cd picker | ✓ | ✓ |
| [zoxide](https://github.com/ajeetdsouza/zoxide) | Smart `cd` (`z <pattern>`, `zi` for picker) | ✓ | ✓ |
| [direnv](https://direnv.net/) | Load/unload approved project environments | ✓ | ✓ |
| zsh-autosuggestions | Inline command suggestions | ✓ | — |

### Project environments

Add an `.envrc` to a project and run `direnv allow` to approve it. Keep
secrets in an ignored file such as `.env.local`, then load it from `.envrc`
with `dotenv_if_exists .env.local`.

### Git worktrees

`gwt <branch>` enters an existing checkout of the branch or creates a worktree
from the local branch, `origin/<branch>` with tracking, or the current `HEAD`,
in that order. `gwt -c <name> [base]` creates a new branch from the given
revision and defaults to local `main`. `gwt -ct <name> [base]` takes a base branch
name to set the upstream to `origin/<base>` (`origin/main` by default).
Creation rejects an existing branch name or a requested upstream ref that
doesn't exist. New worktrees use `$LOCAL_WORKTREE_ROOT/<repo_name>/<name>`
(default root `~/worktree`). A name like `feature/foo` creates nested
directories.

`gwts` uses fzf to switch between the current repository's worktrees, including
the main checkout. Outside Git, it lists registered worktrees under the root.
`gwtrm` picks a linked worktree in the current repo and asks Git to remove it.
Git refuses dirty or locked worktrees.

### Keybinds

zsh runs in vi mode (`bindkey -v`).

| Keys | zsh | bash |
|------|-----|------|
| `Ctrl+R` | atuin history search | fzf history search |
| `Ctrl+T` | fzf file picker | fzf file picker |
| `Alt+C` | fzf `cd` to subdir | fzf `cd` to subdir |
| `Ctrl+O` | edit the command line in `$EDITOR` | — |
| `Ctrl+P` | edit the last command in `$EDITOR`; runs it only if changed | — |
| `→` | accept inline autosuggestion | — |
| `↑` | classic line recall (atuin's up-arrow is disabled) | — |

### Refresh atuin's local history

```bash
atuin import zsh    # one-time import of existing zsh history
atuin sync          # only if you've registered for sync (off by default)
```

## NVIM

### Build from source

Needed wherever the distro nvim is below 0.12.0 (EL9 ships 0.8.0, Ubuntu
24.04 0.9.5). Build deps:
cmake, gettext and a C compiler (upstream `BUILD.md` lists the rest).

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

### Keybinds

Leader: `Space`; localleader: `\`. `<leader>sk` searches the live keymaps.

#### General

| Keys | Action |
|------|--------|
| `<Esc>` | Clear search highlight |
| `<leader>mc` | Clear multicursors |
| `<leader>t` | Open terminal |
| `<Esc><Esc>` | Exit terminal mode |
| `<leader>cp` | Copy absolute path |
| `<leader>cr` | Copy relative path |
| `<leader>f` | Format (conform/LSP; n and x) |
| `<C-BS>` / `<C-h>` | Delete previous word (insert and command line) |
| `-` | Open parent directory (Oil) |
| `<C-x>` | Oil: open entry in a horizontal split (`<C-h>` is nav) |
| `:Undotree` | Toggle undo tree |
| `<C-d>` / `<C-u>` | Half-page down / up, recentred |

Commands: `:TrimTrailspace` (trailing whitespace and blank lines),
`:ToggleHipatterns` (TODO/FIXME/hex highlighting), `:ToggleIndentScope`,
`:GoToContext [n]` (jump to the enclosing context line, `n` levels up),
`:SessionTrack` / `:SessionUntrack` (keep a `Session.vim` that
tmux-resurrect restores), `:ToggleUi2` (experimental message/cmdline UI),
`:Calendar`, `:Games` (needs a games.nvim server and password; see
`games.lua`).

#### Yank / Paste

`y`/`p` use the system clipboard directly (`clipboard=unnamedplus`).

| Keys | Mode | Action |
|------|------|--------|
| `<leader>p` | x | Paste without overwriting register |
| `<leader>cb` | n | Copy entire buffer to clipboard |

#### Windows / Navigation

| Keys | Action |
|------|--------|
| `<C-h/j/k/l>` | Move across nvim splits and tmux panes (smart-splits, loaded eagerly — see repo-root `CLAUDE.md`) |
| `<C-\>` | Tmux previous pane |
| `<A-arrows>` | Resize split |

#### Buffers

| Keys | Action |
|------|--------|
| `<Tab>` | Next buffer |
| `<S-Tab>` | Previous buffer |
| `<leader>bd` | Delete buffer (keep window layout) |

Commands: `:BufCloseOthers`, `:BufCloseLeft`, `:BufCloseRight` (relative to the
tabline).

#### Telescope (`<leader>s`)

| Keys | Action |
|------|--------|
| `<leader>sf` | Find files |
| `<leader>sg` | Live grep |
| `<leader>sw` | Grep word under cursor |
| `<leader>sd` | Diagnostics |
| `<leader>sh` | Help tags |
| `<leader>sk` | Keymaps |
| `<leader>ss` | LSP symbols |
| `<leader>sr` | Resume last search |
| `<leader>sR` | Pick from picker history (multiple previous searches) |
| `<leader>s.` | Recent files |
| `<leader>sn` | Neovim config files |
| `<leader>so` | Files in current dir (Oil dir, file's dir, or cwd) |
| `<leader>st` | Grep in current dir (Oil dir, file's dir, or cwd) |
| `<leader>sW` | Grep word in current dir |
| `<leader>s/` | Grep in open files |
| `<leader>sa` | Search actions (registered command palette) |
| `<leader>/` | Fuzzy search current buffer |
| `<leader><leader>` | Find buffers |
| `<C-r>` | Inside a picker: refresh results, keeping the prompt |

#### LSP

| Keys | Action |
|------|--------|
| `gd` | Go to definition |
| `K` | Hover info |
| `gi` | Go to implementation |
| `<leader>rn` | Rename symbol |
| `<leader>ca` | Code action |
| `[d` / `]d` | Prev / next diagnostic |

Commands: `:ToggleDiagnostics`, `:ToggleDiagnosticVirtualText`,
`:ToggleInlayHints`, `:DiagnosticsToQuickfix`, `:LspLog`.

#### Git Hunks (Gitsigns)

| Keys | Action |
|------|--------|
| `]c` / `[c` | Next / prev hunk (native jump in diff windows) |
| `<leader>gs` | Stage hunk (repeat to unstage) |
| `<leader>gp` | Preview hunk |
| `<leader>gu` | Reset hunk |

Inline blame for the current line is on by default. `:ToggleGitBlame` toggles it,
and `:CopyCommitHash` copies the current line's commit hash.

#### Treesitter

| Keys | Mode | Action |
|------|------|--------|
| `af` / `if` | x, o | Outer / inner function |
| `ac` / `ic` | x, o | Outer / inner class |
| `aa` / `ia` | x, o | Outer / inner parameter |
| `]m` / `[m` | n, x, o | Next / prev function start |
| `]M` / `[M` | n, x, o | Next / prev function end |
| `]]` / `[[` | n, x, o | Next / prev class start |
| `][` / `[]` | n, x, o | Next / prev class end |
| `]a` / `[a` | n, x, o | Next / prev parameter |
| `<leader>a` / `<leader>A` | n | Swap with next / previous parameter |
| `]n` / `[n` | x | Select next / previous node (nvim builtin) |
| `]N` / `[N` | x | Select next / previous sibling node (nvim builtin) |

nvim's builtin `an` / `in` (parent / child node) are shadowed by mini.ai's
`an` / `in` below.

#### Text Objects (mini.ai, mini.indentscope)

| Keys | Mode | Action |
|------|------|--------|
| `a{id}` / `i{id}` | x, o | Around / inside: `b` bracket, `q` quote, `t` tag, `?` prompt, any punctuation (`f`, `c`, `a` stay treesitter's) |
| `an{id}` / `in{id}` | x, o | Around / inside the next one |
| `al{id}` / `il{id}` | x, o | Around / inside the last one |
| `g[` / `g]` | n, x, o | Move to left / right edge of an "around" object |
| `ai` / `ii` | x, o | Indent scope with / without border |
| `[i` / `]i` | n, x, o | Indent scope top / bottom |

#### Surround

| Keys | Mode | Action |
|------|------|--------|
| `ys{motion}{char}` | n | Add surround |
| `yss{char}` | n | Surround current line |
| `ds{char}` | n | Delete surround |
| `cs{old}{new}` | n | Change surround |
| `S{char}` | x | Surround selection |

#### Comments (nvim builtin)

| Keys | Mode | Action |
|------|------|--------|
| `gc{motion}` | n | Toggle comment over motion |
| `gcc` | n | Toggle comment on current line |
| `gc` | x | Toggle comment on selection |

#### Search & Replace (grug-far)

VS Code-style search panel with separate fields for Search, Replacement, Files Filter
(supports globs like `src/**/*.cpp`, `!**/test/**`), and Flags (prefilled
`--ignore-case --hidden`).

Launch with `<leader>hh` or `:GrugFar`; `:GrugFarWord` prefills the word under
the cursor, `:GrugFarAst` searches structurally with ast-grep. Inside the panel:

| Keys | Action |
|------|--------|
| `\r` | Replace all |
| `\q` | Send results to quickfix |
| `\s` | Sync edits back to result locations |
| `\l` | Sync current line |
| `\f` | Refresh search |
| `\t` | Open search history |
| `<CR>` | Go to location / pick history entry |
| `q` | Close |

#### Diffview

`:DiffviewOpen`, `:DiffviewFileHistory`, `:DiffviewClose`. Inside a diffview tab:

| Keys | Where | Action |
|------|-------|--------|
| `\e` / `\b` | diff view, file panel, history panel | Focus / toggle the file panel |
| `\co` / `\ct` / `\cb` / `\ca` | diff view | Conflict hunk: choose ours / theirs / base / all |
| `\cO` / `\cT` / `\cB` / `\cA` | diff view, file panel | Whole file: choose ours / theirs / base / all |

#### Completion (blink.cmp)

| Keys | Action |
|------|--------|
| `<C-Space>` | Trigger completion |
| `<CR>` | Confirm selection |
| `<C-n>` | Next item / snippet jump |
| `<C-p>` | Prev item / snippet jump |
| `<C-y>` | Accept (command-line completion) |

#### Markdown (markdown buffers only)

Emphasis keys: `b` bold, `i` italic, `c` code, `s` strikethrough.

| Keys | Mode | Action |
|------|------|--------|
| `gs{motion}{key}` | n | Toggle emphasis over motion (`gsiwb` = bold word) |
| `gs{key}` | x | Toggle emphasis on selection |
| `gss{key}` | n | Toggle emphasis on current line (`gssb` = bold line) |
| `gsd{key}` | n | Delete surrounding emphasis (`gsdb` = remove bold) |
| `gsc{old}{new}` | n | Change emphasis (`gscbi` = bold → italic) |
| `gl{motion}` / `gl` | n / x | Add link |
| `gx` | n | Follow link |
| `]]` / `[[` | n | Next / prev heading (overrides the class motion) |
| `]p` | n | Parent heading |
| `]h` | n | Current heading |
| `\l` / `\L` | n | Insert list item below / above |
| `\t` | n, x | Toggle task checkbox (x: whole range) |
| `\n` | n | Renumber ordered list |

Commands: `:MarkdownPreviewToggle` (browser preview; `:LivePreview start|close`
underneath), `:RenderMarkdown toggle` (in-buffer rendering).

#### Epoch Converter

| Command | Action |
|---------|--------|
| `:Epoch <ts>` / `:'<,'>Epoch` | Convert timestamp arg or visual range |
| `:Epoch` | Popup: type a timestamp/date, `<CR>` converts, `y` yanks result, `q` closes |
| `:'<,'>EpochCopy` / `:EpochCopy` | Convert range and copy / copy last result |
| `:EpochSetTimezone <hours>` | Set timezone offset in hours (default `5.5`) |
| `:EpochSetGranularity <unit>` | Set unit (ns/us/ms/s) |
