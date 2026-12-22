# Dotfiles

My macOS and Linux setup for WezTerm, tmux, Neovim, zsh, Bash, Claude Code
and Codex. [GNU Stow](https://www.gnu.org/software/stow/) links each package
into `$HOME`. For example, [tmux/.tmux.conf](tmux/.tmux.conf) becomes `~/.tmux.conf`.

**[Install](INSTALL.md)** · [Update an existing machine](INSTALL.md#updating) · [Package layout](INSTALL.md#layout) · [Agent hooks](INSTALL.md#install-agent-hooks)

## Quick reference

| Task | Shortcut or command |
| --- | --- |
| Open the [keybinding cheatsheet](#cheatsheet) | `cheatsheet` |
| Move between Neovim splits and tmux panes | `Ctrl-h/j/k/l` |
| Toggle the [agent panel](#tmux) | `Ctrl-A B` |
| Search [Agent Desk](#wezterm) commands | `Ctrl-M o` |
| Search [shell history](#shell) | `Ctrl-R` |
| Switch [Git worktrees](#git-worktrees) | `gwts` |
| Search [Neovim keymaps](#neovim) | `Space s k` |
| Restow added or removed files | `./install_dotfiles.sh link` |

See also [Claude Code and Codex](#claude-code-and-codex) and
[development checks](#development).

## WezTerm

Press `Ctrl-M`, release it, then press `o`. Search for **Agent inbox** to
see local and remote agents, or **Activity timeline** to review recent
changes. Use `Ctrl-M a` for attention, `Ctrl-M b` to go back and `Ctrl-M w`
for open tabs. Inside the selected terminal, `Ctrl-A A` jumps to the agent.

**Open workspace template** creates or reuses a tmux session with Neovim
and a shell. Projects appear for existing checkouts of dotfiles, Agent Desk
and Agent Monitor under `~/shivam`. Agent launches and resumes use the
interactive zsh aliases `CC` and `CX`, including their sandbox and approval
flags. Local history and prompt search stay off.

Each plugin has a [Lua module](wezterm/.config/wezterm/plugins) loaded
after the normal keys. Agent Desk itself comes from GitHub.

### Adding a remote host

1. Run `hostname -s` on the remote machine. Add that short hostname to
   the `trusted` set in [wezterm-agents.py](tmux/.config/tmux/wezterm-agents.py).
   For example, if the SSH alias is `dev` and the machine reports `devbox2`,
   add `"devbox2",` below `"sshivans-mucs",`. Only add hosts where you trust
   the SSH clients and have disabled competing desktop notification hooks.
2. To launch it from `Ctrl-M o` → **Open project or connection**, optionally
   add `{ name = "devbox2", target = "dev" },` to the `connections` table in
   [agent_desk.lua](wezterm/.config/wezterm/plugins/agent_desk.lua). Reload
   WezTerm with `Ctrl-M r`.
3. On the remote host, [install or update the dotfiles](INSTALL.md) and
   [install or update the monitor and agent hooks](INSTALL.md#tmux-agent-monitor).
   Reload an existing tmux server with `Ctrl-A r`. WezTerm runs only on the Mac.
4. In a new WezTerm tab outside local tmux, run `ssh dev`, then
   `tmux new-session -A -s main`. Start an agent and check `Ctrl-M o` →
   **Agent inbox**. Plain SSH carries the feed and desktop alerts automatically.
   Mosh drops both.

## tmux

Press `Ctrl-A`, release it, then press the key below. Uppercase letters use Shift.

| Key | Action |
| --- | --- |
| `B` | Toggle the left-side agent panel |
| `G` | Open the wide agent picker |
| `A` | Jump to a waiting request or unseen completion |
| `J` / `K` | Jump to the next or previous agent |
| `V` | Preview an agent without clearing its unread status |
| `N` | Name the current agent or clear its label |
| `Q` | Return to the pane where you started |
| `Enter` | Open a shell popup in the current directory |
| `r` | Reload the configuration |
| `I` | Install missing plugins through TPM |
| `U` | Update plugins through TPM |

[tmux-agent-monitor](https://github.com/shivamshivanshu/tmux-agent-monitor)
finds Claude Code and Codex processes across sessions on one tmux server.
Install the [Claude Code and Codex plugins](INSTALL.md#install-agent-hooks) on each
host for RUN, WAIT and DONE. A newly detected agent shows IDLE until its
first status event. Only an explicit preview reads the pane's text.

The `CX` alias starts Codex with `--approve-for-me`, so automatic reviews
stay RUN and send no approval toast. Restart Codex with the appropriate
flags if you change reviewers.

The [WezTerm feed and desktop alerts](INSTALL.md#wezterm-agent-notifications)
start automatically for local WezTerm and direct WezTerm SSH to
`sshivans-mucs`. Use plain SSH for this workflow. Mosh drops the messages.

The 34-column panel opens on the left. `Ctrl-A B` toggles it
for the session. It follows the session's current window and leaves focus in
your work pane. Use `Ctrl-h/j/k/l` to move as usual. In either list, press
`a` to toggle the WAIT and DONE filter, `Enter` to jump to an agent or
`q` to close the list.

The panel hides while detached, in windows shared across sessions, or when
the window is zoomed, has synchronized panes or is under 115 columns wide.
It returns when those conditions clear. Use `Ctrl-A G` while the panel is hidden.

Continuum saves every 15 minutes. The monitor briefly hides the
panel during those saves and when you press `Ctrl-A Ctrl-S`. This excludes
the panel from restored layouts and scrollback on either side. Your real
Claude and Codex panes remain in the save.

Each save also records the exact Claude and Codex chats. Restoring the
layout runs `CC --resume` or `CX resume` with that chat in its pane, or opens
the chat picker if the ID is unknown. See
[chat resume](INSTALL.md#optional-monitor-features) for the requirements.

## Cheatsheet

`cheatsheet` (an interactive-shell alias for `cheatsheet.py`) regenerates
`~/.cache/cheatsheet.html` from the live configs and prints its `file://` URL.
For a live server that runs until stopped (or reboot):

```bash
cheatsheet --serve --port 36969 >/dev/null 2>&1 & disown   # start, detached
lsof -i :36969                                             # what's on the port
kill $(lsof -ti :36969)                                    # stop; rerun start to restart
```

The server listens on `127.0.0.1`. To reach it from another machine, run
`ssh -L 36969:localhost:36969 <host>`.

## Shell

zsh reads `~/.zshrc.d/` and Bash reads `~/.bashrc.d/`. Each shell loads
tools in order from its own config and keeps its own history settings.
Both share [aliases, fzf and worktree helpers](shell/.config/shell).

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

## Claude Code and Codex

Both agents use [the same rules](agents/.agents/AGENTS.md) and
[shared skills](agents/.agents/skills). Codex reads them from `~/.agents`
and the linked `~/.codex/AGENTS.md`. Claude imports the rules from
`~/.claude/CLAUDE.md` and follows directory links in `~/.claude/skills`.

On a fresh install, the [default settings](INSTALL.md#existing-files) register
`session_start.py` and the rtk Bash hook. Existing settings stay local.
Session startup creates a dated
scratchpad under `~/claude_notes` or `~/codex_notes` and surfaces handoffs,
`/wip` checkpoints and output styles. Review Codex commands in `/hooks` after
changes.

<details>
<summary>Skills, Claude agents and output styles</summary>

Keep shared skills free of work-specific names, hostnames and ticket prefixes.
To add a skill, create `agents/.agents/skills/<name>/SKILL.md`, link its directory
from Claude and restow.

```bash
name=my-skill
ln -s "../../../agents/.agents/skills/$name" "claude/.claude/skills/$name"
./install_dotfiles.sh link
```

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

- [Claude agents](claude/.claude/agents) include `simple-implementer` for
  well-defined subtasks and `verifier` for builds, tests and regressions.
- [Output styles](claude/.claude/output-styles) are opt-in. Use
  `/output-style Teaching` for worked examples or `/output-style Recall`
  to write the deciding code yourself.
- [`/wrap`](claude/.claude/commands/wrap.md) closes a session with an optional
  handoff, then runs session-insight and teacher.

</details>

## Neovim

`Space` is the leader and `\` is the local leader. Press `Space s k` to
search the live keymaps. See [build instructions](INSTALL.md#build-from-source)
if the system version is too old.

<details>
<summary>Neovim keybindings by task</summary>

### General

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

### Yank / Paste

`y`/`p` use the system clipboard directly (`clipboard=unnamedplus`).

| Keys | Mode | Action |
|------|------|--------|
| `<leader>p` | x | Paste without overwriting register |
| `<leader>cb` | n | Copy entire buffer to clipboard |

### Windows / Navigation

| Keys | Action |
|------|--------|
| `<C-h/j/k/l>` | Move across nvim splits and tmux panes (smart-splits, loaded eagerly — see repo-root `CLAUDE.md`) |
| `<C-\>` | Tmux previous pane |
| `<A-arrows>` | Resize split |

### Buffers

| Keys | Action |
|------|--------|
| `<Tab>` | Next buffer |
| `<S-Tab>` | Previous buffer |
| `<leader>bd` | Delete buffer (keep window layout) |

Commands: `:BufCloseOthers`, `:BufCloseLeft`, `:BufCloseRight` (relative to the
tabline).

### Telescope (`<leader>s`)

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

### LSP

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

### Git Hunks (Gitsigns)

| Keys | Action |
|------|--------|
| `]c` / `[c` | Next / prev hunk (native jump in diff windows) |
| `<leader>gs` | Stage hunk (repeat to unstage) |
| `<leader>gp` | Preview hunk |
| `<leader>gu` | Reset hunk |

Inline blame for the current line is on by default. `:ToggleGitBlame` toggles it,
and `:CopyCommitHash` copies the current line's commit hash.

### Treesitter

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

### Text Objects (mini.ai, mini.indentscope)

| Keys | Mode | Action |
|------|------|--------|
| `a{id}` / `i{id}` | x, o | Around / inside: `b` bracket, `q` quote, `t` tag, `?` prompt, any punctuation (`f`, `c`, `a` stay treesitter's) |
| `an{id}` / `in{id}` | x, o | Around / inside the next one |
| `al{id}` / `il{id}` | x, o | Around / inside the last one |
| `g[` / `g]` | n, x, o | Move to left / right edge of an "around" object |
| `ai` / `ii` | x, o | Indent scope with / without border |
| `[i` / `]i` | n, x, o | Indent scope top / bottom |

### Surround

| Keys | Mode | Action |
|------|------|--------|
| `ys{motion}{char}` | n | Add surround |
| `yss{char}` | n | Surround current line |
| `ds{char}` | n | Delete surround |
| `cs{old}{new}` | n | Change surround |
| `S{char}` | x | Surround selection |

### Comments (nvim builtin)

| Keys | Mode | Action |
|------|------|--------|
| `gc{motion}` | n | Toggle comment over motion |
| `gcc` | n | Toggle comment on current line |
| `gc` | x | Toggle comment on selection |

### Search & Replace (grug-far)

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

### Diffview

`:DiffviewOpen`, `:DiffviewFileHistory`, `:DiffviewClose`. Inside a diffview tab:

| Keys | Where | Action |
|------|-------|--------|
| `\e` / `\b` | diff view, file panel, history panel | Focus / toggle the file panel |
| `\co` / `\ct` / `\cb` / `\ca` | diff view | Conflict hunk: choose ours / theirs / base / all |
| `\cO` / `\cT` / `\cB` / `\cA` | diff view, file panel | Whole file: choose ours / theirs / base / all |

### Completion (blink.cmp)

| Keys | Action |
|------|--------|
| `<C-Space>` | Trigger completion |
| `<CR>` | Confirm selection |
| `<C-n>` | Next item / snippet jump |
| `<C-p>` | Prev item / snippet jump |
| `<C-y>` | Accept (command-line completion) |

### Markdown (markdown buffers only)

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

### Epoch Converter

| Command | Action |
|---------|--------|
| `:Epoch <ts>` / `:'<,'>Epoch` | Convert timestamp arg or visual range |
| `:Epoch` | Popup: type a timestamp/date, `<CR>` converts, `y` yanks result, `q` closes |
| `:'<,'>EpochCopy` / `:EpochCopy` | Convert range and copy / copy last result |
| `:EpochSetTimezone <hours>` | Set timezone offset in hours (default `5.5`) |
| `:EpochSetGranularity <unit>` | Set unit (ns/us/ms/s) |

</details>

## Development

Run `bash tests/install_functions_test.sh` to check the installer with
stubbed package managers. See [CLAUDE.md](CLAUDE.md) for tool-specific checks.

`auto` and `link` set `core.hooksPath` to `.githooks` in this checkout.
The [pre-commit hook](.githooks/pre-commit) runs StyLua for Lua, shfmt for
Bash and shell scripts, and `zsh -n` for zsh files. Missing tools block commits
that need them. To disable the hooks, run `git config --unset core.hooksPath`.

Formatters edit the working copy, including unstaged hunks. If a formatter
changes a file, review it, stage the intended changes with `git add -p` and
commit again. Neovim and the hook both use StyLua from `PATH`. Remove any
Mason copy with `:MasonUninstall stylua`.
