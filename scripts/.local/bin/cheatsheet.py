#!/usr/bin/env python3
"""Keybind cheatsheet generated live from the dotfiles configs."""

from __future__ import annotations

import argparse
import ast
import html
import json
import os
import re
import subprocess
import sys
from collections import defaultdict
from collections.abc import Callable, Iterable, Iterator
from dataclasses import dataclass, field
from itertools import groupby
from operator import itemgetter
from pathlib import Path

Row = tuple[str, str, str]
NvimDump = dict[str, list[dict[str, str]]]


@dataclass(frozen=True)
class Section:
    title: str
    rows: list[Row]


@dataclass(frozen=True)
class ToolContent:
    sections: list[Section]
    notes: list[str] = field(default_factory=list)


@dataclass(frozen=True)
class Tool:
    title: str
    sections: list[Section] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)
    error: str | None = None


SPACE_KEY = "<Space>"
_BANNER_RE = re.compile(r"^###\s*─+\s*(.+?)\s*─+\s*$")
_NUMBER_RE = re.compile(r"\d+")
_MIN_COLLAPSED_RUN = 3


def repo_root() -> Path:
    here = Path(__file__).resolve()
    for parent in here.parents:
        if (parent / "tmux" / ".tmux.conf").is_file():
            return parent
    raise FileNotFoundError(f"no ancestor of {here} contains tmux/.tmux.conf")


def _join_continuations(lines: Iterable[str]) -> list[str]:
    out: list[str] = []
    buf = ""
    for line in lines:
        stripped = line.rstrip()
        if stripped.endswith("\\"):
            buf += stripped[:-1] + " "
        else:
            out.append(buf + stripped)
            buf = ""
    if buf:
        out.append(buf)
    return out


def _comment_text(line: str, marker: str = "#") -> str:
    return line.lstrip(marker + " ").strip()


def _key_label(key: str) -> str:
    return SPACE_KEY if key == " " else key


def _lua_string_field(text: str, name: str) -> str | None:
    m = re.search(rf"""\b{re.escape(name)}\s*=\s*(["'])(.+?)\1""", text, re.S)
    return m.group(2) if m else None


def _sections_from(titled_rows: Iterable[tuple[str, Row]]) -> list[Section]:
    return [
        Section(title, [row for _, row in group])
        for title, group in groupby(titled_rows, key=itemgetter(0))
    ]


def _row_shape(row: Row) -> Row:
    key, action, desc = row
    return (_NUMBER_RE.sub("#", key), _NUMBER_RE.sub("#", action), desc)


def _numbered_span(first: str, last: str) -> str:
    last_numbers = iter(_NUMBER_RE.findall(last))
    return _NUMBER_RE.sub(lambda m: f"{m.group()}..{next(last_numbers)}", first)


def _span_row(first: Row, last: Row) -> Row:
    (first_key, first_action, desc), (last_key, last_action, _) = first, last
    return (_numbered_span(first_key, last_key), _numbered_span(first_action, last_action), desc)


def _collapse_numbered_runs(rows: list[Row]) -> list[Row]:
    collapsed: list[Row] = []
    for _, group in groupby(rows, key=_row_shape):
        run = list(group)
        if len(run) >= _MIN_COLLAPSED_RUN and _NUMBER_RE.search(run[0][0]):
            collapsed.append(_span_row(run[0], run[-1]))
        else:
            collapsed.extend(run)
    return collapsed


_TMUX_PREFIX_RE = re.compile(r"^set\s+-g\s+prefix\s+(\S+)", re.M)
_TMUX_BIND_RE = re.compile(r"^(?:bind|bind-key)\s+(.*)$")
_TMUX_TRAILING_COMMENT_RE = re.compile(r"\s#(?!\{)\s*(.+)$")


def _tmux_key_display(flags: list[str], table: str | None, key: str) -> str:
    if table:
        prefix = f"{table}: "
    elif "-n" in flags:
        prefix = ""
    else:
        prefix = "prefix "
    suffix = " (repeat)" if "-r" in flags else ""
    return prefix + key + suffix


def _unquote(token: str) -> str:
    return token[1:-1] if len(token) >= 3 and token[0] == token[-1] and token[0] in "'\"" else token


def _tmux_row(bind_args: str, comment_above: str) -> Row | None:
    tokens = bind_args.split()
    flags: list[str] = []
    table: str | None = None
    while tokens and tokens[0].startswith("-") and len(tokens[0]) > 1:
        flag = tokens.pop(0)
        flags.append(flag)
        if flag == "-T" and tokens:
            table = tokens.pop(0)
    if not tokens:
        return None
    command = " ".join(tokens[1:])
    desc = comment_above
    if trailing := _TMUX_TRAILING_COMMENT_RE.search(command):
        command, desc = command[: trailing.start()].rstrip(), trailing.group(1)
    return (_tmux_key_display(flags, table, _unquote(tokens[0])), command, desc)


def _tmux_rows(lines: Iterable[str]) -> Iterator[tuple[str, Row]]:
    title = "General"
    comment: str | None = None
    for line in map(str.strip, _join_continuations(lines)):
        if banner := _BANNER_RE.match(line):
            title, comment = banner.group(1), None
        elif line.startswith("#"):
            if comment is None:
                comment = _comment_text(line)
        else:
            bind = _TMUX_BIND_RE.match(line)
            if bind and (row := _tmux_row(bind.group(1), comment or "")):
                yield title, row
            comment = None


def parse_tmux(root: Path) -> ToolContent:
    text = (root / "tmux" / ".tmux.conf").read_text()
    prefix_match = _TMUX_PREFIX_RE.search(text)
    return ToolContent(
        _sections_from(_tmux_rows(text.splitlines())),
        notes=[
            f"prefix: {prefix_match.group(1) if prefix_match else '?'}",
            "TPM plugin binds (extrakto prefix+Tab, resurrect) aren't parsed.",
        ],
    )


_HERDR_FIELD_RE = re.compile(r"^(\w+)\s*=\s*(.+)$", re.M)


def parse_herdr(root: Path) -> ToolContent:
    text = (root / "herdr/.config/herdr/config.toml").read_text()
    keys: dict[str, str | list[str]] = {}
    commands: list[Row] = []
    for block in re.split(r"(?m)^(?=\[)", text):
        table, _, body = block.partition("\n")
        if table not in {"[keys]", "[[keys.command]]"}:
            continue
        fields = {k: ast.literal_eval(v) for k, v in _HERDR_FIELD_RE.findall(body)}
        if table == "[keys]":
            keys = fields
        else:
            commands.append((fields["key"], fields["command"], fields.get("description", "")))
    descriptions = {
        "split_vertical": "Split right",
        "split_horizontal": "Split down",
        "copy_mode": "Search with / or ?, select with v, copy with y",
        "edit_scrollback": "Open scrollback in an editor",
        "last_pane": "Herdr intercepts Ctrl-\\ even in Neovim. Use Ctrl-w p for the previous Neovim window.",
    }
    bindings = [
        (key, action, descriptions.get(action, ""))
        for action, binding in keys.items()
        if action != "prefix"
        for key in ([binding] if isinstance(binding, str) else binding)
    ]
    return ToolContent(
        [Section("Bindings", bindings), Section("Commands", commands)],
        notes=[
            f"Use {keys['prefix']} as the prefix.",
            "The tmux shortcuts for grouped input (b/g/e), extrakto (Tab) and last window (a) are unbound.",
        ],
    )


_ALIAS_RE = re.compile(r"""alias\s+([\w.-]+)=(['"])(.*?)\2""")
_FUNC_RE = re.compile(r"^([A-Za-z]\w*)\(\)\s*\{", re.M)
_USAGE_RE = re.compile(r"usage:\s*([^\"']+)")
_FZF_VAR_RE = re.compile(r"\b(FZF_\w+)=")
_ZSH_BINDKEY_RE = re.compile(r"^\s*bindkey\s+.*$", re.M)


def _function_rows(text: str) -> list[Row]:
    header = next((_comment_text(line) for line in text.splitlines() if line.startswith("#")), "")
    matches = list(_FUNC_RE.finditer(text))
    body_ends = [m.start() for m in matches[1:]] + [len(text)]
    rows: list[Row] = []
    for m, body_end in zip(matches, body_ends):
        usage = _USAGE_RE.search(text, m.end(), body_end)
        rows.append((m.group(1), usage.group(1).strip() if usage else m.group(1), header))
    return rows


def parse_shell(root: Path) -> ToolContent:
    shell_dir = root / "shell" / ".config" / "shell"
    aliases = [
        (name, value, "")
        for name, _, value in _ALIAS_RE.findall((shell_dir / "alias.sh").read_text())
    ]
    keybinds = (root / "zsh" / ".zshrc.d" / "keybinds.zsh").read_text()
    zsh_binds = [(bind.strip(), "", "") for bind in _ZSH_BINDKEY_RE.findall(keybinds)]
    fzf_vars = sorted(set(_FZF_VAR_RE.findall((shell_dir / "fzf.sh").read_text())))
    return ToolContent(
        [
            Section("Aliases (alias.sh)", aliases),
            Section("Functions (worktree.sh)", _function_rows((shell_dir / "worktree.sh").read_text())),
            Section("zsh binds (keybinds.zsh)", zsh_binds),
        ],
        notes=["fzf defaults (fzf.sh sets env only, no key binds): " + ", ".join(fzf_vars)],
    )


_WEZTERM_ENTRY_RE = re.compile(r"\{\s*key\s*=")
_WEZTERM_ACTION_RE = re.compile(r"action\s*=\s*(.+)\}\s*$", re.S)
_WEZTERM_LEADER_RE = re.compile(r"\bleader\s*=\s*(\{[^}]*\})")
_WEZTERM_ACTION_PREFIX_RE = re.compile(r"^(wezterm\.action|act)\.")
_WHITESPACE_RE = re.compile(r"\s+")
_WEZTERM_UNBIND_ACTION = "DisableDefaultAssignment"


def _find_wezterm_leader(root: Path) -> str | None:
    for lua in sorted((root / "wezterm").rglob("*.lua")):
        if block := _WEZTERM_LEADER_RE.search(lua.read_text()):
            key = _lua_string_field(block.group(1), "key")
            mods = _lua_string_field(block.group(1), "mods")
            if key and mods:
                return f"{mods}+{key}"
    return None


def _short_action(action: str) -> str:
    action = _WHITESPACE_RE.sub(" ", action).strip().rstrip(",")
    return _WEZTERM_ACTION_PREFIX_RE.sub("", action)


def _balanced_brace_end(text: str, start: int) -> int:
    depth = 0
    for i in range(start, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return i + 1
    return start


def _line_above(text: str, pos: int) -> str:
    lines = text[:pos].rsplit("\n", 2)
    return lines[-2].strip() if len(lines) >= 2 else ""


def _wezterm_rows(text: str) -> Iterator[Row]:
    for m in _WEZTERM_ENTRY_RE.finditer(text):
        entry = text[m.start() : _balanced_brace_end(text, m.start())]
        key = _lua_string_field(entry, "key")
        action_match = _WEZTERM_ACTION_RE.search(entry)
        if not (key and action_match):
            continue
        action = _short_action(action_match.group(1))
        if action == _WEZTERM_UNBIND_ACTION:
            continue
        mods = _lua_string_field(entry, "mods")
        above = _line_above(text, m.start())
        desc = _comment_text(above, "-") if above.startswith("--") else ""
        yield (f"{mods}+{key}" if mods else key, action, desc)


def parse_wezterm(root: Path) -> ToolContent:
    path = root / "wezterm" / ".config" / "wezterm" / "shivam" / "keys.lua"
    leader = _find_wezterm_leader(root)
    text = path.read_text()
    sections = [Section("keys.lua", list(_wezterm_rows(text)))]
    if desk := re.search(r"\bM\.agent_desk\s*=\s*\{([^}]*)\}", text):
        labels = {
            "menu": "Fuzzy action menu",
            "attention": "Focus waiting or unread work",
            "back": "Jump back",
            "overview": "Workspace overview",
        }
        rows = [
            (f"LEADER+{key}", labels.get(action, action), "")
            for action, key in re.findall(r"""(\w+)\s*=\s*["']([^"']+)["']""", desk.group(1))
        ]
        if rows:
            sections.append(Section("Agent Desk", rows))
    return ToolContent(
        sections,
        notes=[
            f"leader: {leader}" if leader else "leader: not set",
            f"{_WEZTERM_UNBIND_ACTION} entries (defaults unbound so tmux owns panes) are omitted.",
        ],
    )


_TOML_TABLE_RE = re.compile(r"^\[([^\]]+)\]")
_TOML_TRAILING_COMMENT_RE = re.compile(r"""(?<=['"\]])\s*#\s*(.*)$""")
_AEROSPACE_MODE_TABLE_RE = re.compile(r"^mode\.(\w+)\.binding$")
_AEROSPACE_BIND_RE = re.compile(r"^([\w-]+)\s*=\s*(.+)$")
_AEROSPACE_MAIN_MODE = "main"
_AEROSPACE_RETURN_TO_MAIN = f"mode {_AEROSPACE_MAIN_MODE}"


def _aerospace_command(toml_value: str) -> str:
    value = ast.literal_eval(_TOML_TRAILING_COMMENT_RE.sub("", toml_value))
    steps = value if isinstance(value, list) else [value]
    return "; ".join(step for step in steps if step != _AEROSPACE_RETURN_TO_MAIN)


def _aerospace_rows(lines: Iterable[str]) -> Iterator[tuple[str, Row]]:
    title = "General"
    in_binding_table = False
    comment: str | None = None
    for line in map(str.strip, lines):
        if banner := _BANNER_RE.match(line):
            title, comment = banner.group(1), None
        elif table := _TOML_TABLE_RE.match(line):
            mode = _AEROSPACE_MODE_TABLE_RE.match(table.group(1))
            in_binding_table = mode is not None
            if mode and mode.group(1) != _AEROSPACE_MAIN_MODE:
                title = f"mode: {mode.group(1)}"
            comment = None
        elif line.startswith("#"):
            if comment is None:
                comment = _comment_text(line)
        else:
            bind = _AEROSPACE_BIND_RE.match(line) if in_binding_table else None
            if bind and (command := _aerospace_command(bind.group(2))):
                trailing = _TOML_TRAILING_COMMENT_RE.search(bind.group(2))
                yield title, (bind.group(1), command, trailing.group(1) if trailing else comment or "")
            comment = None


def parse_aerospace(root: Path) -> ToolContent:
    path = root / "aerospace" / ".config" / "aerospace" / "aerospace.toml"
    return ToolContent(
        _sections_from(_aerospace_rows(path.read_text().splitlines())),
        notes=[
            "Mode binds other than main apply only after entering that mode.",
            f"The return to main ({_AEROSPACE_RETURN_TO_MAIN}) is omitted from mode binds.",
        ],
    )


_NVIM_MODES = ("n", "x", "o", "i", "t")
_NVIM_TIMEOUT_S = 20
_NVIM_CMD_LOAD = (
    "+lua pcall(function() local names = {} "
    "for _, p in ipairs(require('lazy').plugins()) do names[#names+1] = p.name end "
    "require('lazy').load({plugins = names}) end)"
)
_NVIM_CMD_DUMP = (
    "+lua local maps = {} "
    f"for _, mode in ipairs({{{','.join(repr(m) for m in _NVIM_MODES)}}}) do "
    "for _, m in ipairs(vim.api.nvim_get_keymap(mode)) do "
    "if m.desc and m.desc ~= '' then "
    "maps[#maps+1] = {mode = mode, lhs = m.lhs, desc = m.desc} end end end "
    "local cmds = {} "
    "for name, c in pairs(vim.api.nvim_get_commands({builtin = false})) do "
    "cmds[#cmds+1] = {name = name, desc = type(c.definition) == 'string' "
    "and c.definition:sub(1, 80) or ''} end "
    "io.write(vim.json.encode({maps = maps, cmds = cmds}))"
)


def _nvim_leader(init_text: str, var: str) -> str:
    value = _lua_string_field(init_text, f"vim.g.{var}")
    return value.replace("\\\\", "\\") if value else " "


def _start_nvim_dump(*nvim_args: str) -> subprocess.Popen[str]:
    return subprocess.Popen(
        ["nvim", "--headless", *nvim_args, _NVIM_CMD_DUMP, "+qa"],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )


def _read_nvim_dump(proc: subprocess.Popen[str]) -> NvimDump:
    out, err = proc.communicate(timeout=_NVIM_TIMEOUT_S)
    start, end = out.find("{"), out.rfind("}")
    if start < 0 or end <= start:
        raise ValueError(f"no JSON object in nvim output (stderr: {err[:200]})")
    return json.loads(out[start : end + 1])


def _nvim_dumps(*arg_sets: tuple[str, ...]) -> list[NvimDump]:
    procs = [_start_nvim_dump(*args) for args in arg_sets]
    try:
        return [_read_nvim_dump(proc) for proc in procs]
    finally:
        for proc in procs:
            if proc.poll() is None:
                proc.kill()
                proc.wait()


def _map_identity(m: dict[str, str]) -> tuple[str, str, str]:
    return (m["mode"], m["lhs"], m["desc"])


def _display_lhs(lhs: str, leader: str) -> str:
    if lhs.startswith(leader):
        lhs = "<leader>" + lhs[len(leader) :]
    return lhs.replace(" ", SPACE_KEY)


def _mode_rank(combo: str) -> tuple[int, str]:
    return (_NVIM_MODES.index(combo.split()[0]), combo)


def parse_nvim(root: Path) -> ToolContent:
    configured, builtin = _nvim_dumps((_NVIM_CMD_LOAD,), ("--clean",))
    builtin_maps = {_map_identity(m) for m in builtin["maps"]}
    builtin_cmds = {c["name"] for c in builtin["cmds"]}
    init_text = (root / "nvim" / ".config" / "nvim" / "init.lua").read_text()
    leader = _nvim_leader(init_text, "mapleader")

    modes_by_map: defaultdict[tuple[str, str], list[str]] = defaultdict(list)
    for m in configured["maps"]:
        if _map_identity(m) not in builtin_maps and not m["lhs"].startswith("<Plug>"):
            modes_by_map[(_display_lhs(m["lhs"], leader), m["desc"])].append(m["mode"])

    rows_by_modes: defaultdict[str, list[Row]] = defaultdict(list)
    for (lhs, desc), modes in modes_by_map.items():
        rows_by_modes[" ".join(sorted(set(modes), key=_NVIM_MODES.index))].append((lhs, desc, ""))

    sections = [
        Section(f"mode: {combo}", sorted(rows_by_modes[combo]))
        for combo in sorted(rows_by_modes, key=_mode_rank)
    ]
    cmd_rows = sorted(
        (f":{c['name']}", c["desc"], "") for c in configured["cmds"] if c["name"] not in builtin_cmds
    )
    sections.append(Section("user commands", cmd_rows))
    localleader = _nvim_leader(init_text, "maplocalleader")
    return ToolContent(
        sections,
        notes=[
            f"leader: {_key_label(leader)}",
            f"localleader: {_key_label(localleader)}  (buffer-local plugin/filetype maps)",
            "Buffer-local maps (LSP, oil, markdown, ...) are hand-kept under nvim plugin defaults.",
            "Nvim's built-in default maps and commands (nvim --clean) are omitted.",
        ],
    )


_PLUGIN_DEFAULTS: list[Section] = [
    Section("oil.nvim (in oil buffer)", [
        ("<CR>", "open entry under cursor", ""),
        ("-", "go up one directory (keep pressing to ascend)", ""),
        ("edit + :w", "create/rename/delete files by editing lines, save to apply", "oil's core trick"),
        ("<C-s> / <C-x>", "open entry in vertical / horizontal split", "<C-x> is config: <C-h> is freed for smart-splits"),
        ("<C-p>", "preview entry in a float", ""),
        ("g.", "toggle hidden (dot) files", ""),
        ("gs", "change sort order (interactive)", ""),
        ("g?", "show all oil keybinds", ""),
    ]),
    Section("telescope (inside picker, insert mode)", [
        ("<C-q>", "send ALL results to quickfix and open it", ""),
        ("<M-q>", "send only <Tab>-selected results to quickfix", ""),
        ("<Tab> / <S-Tab>", "toggle-select entry and move down/up (multi-select)", ""),
        ("<C-x> / <C-v> / <C-t>", "open result in hsplit / vsplit / new tab", ""),
        ("<C-u> / <C-d>", "scroll the preview window up/down", ""),
        ("<C-r><C-w>", "insert word under cursor into the prompt", ""),
        ("<C-r>", "refresh the picker (find_files rescans the tree)", "config; also normal mode"),
        ("<C-/>", "show all picker mappings", ""),
    ]),
    Section("blink.cmp (insert mode, menu visible)", [
        ("<C-y>", "accept selected completion", "<CR> also accepts (config override)"),
        ("<C-e>", "cancel/hide the menu", ""),
        ("<C-Space>", "open menu; again toggles documentation window", ""),
        ("<C-n> / <C-p>", "next/prev item; if snippet active, jump forward/back", ""),
        ("<C-b> / <C-f>", "scroll documentation window up/down", ""),
        ("<C-s>", "LSP signature help", "nvim builtin; blink's <C-k> is inert with signature disabled"),
        ("<Tab> / <S-Tab> (in : cmdline)", "show completion menu and cycle candidates", "<C-y> accepts"),
    ]),
    Section("mini.ai (2nd char after a/i, an/in, al/il)", [
        ("q", "nearest quotes: '' \"\" ``  (e.g. ciq)", ""),
        ("b", "nearest bracket pair: () [] {}  (e.g. dab)", ""),
        ("( [ { <  vs  ) ] } >", "that specific pair; open form trims inner edge whitespace", "i( vs i)"),
        ("t", "HTML/XML tag pair", ""),
        ("f", "function call name(args)", "plain af/if taken by treesitter function object; reach via anf/inf"),
        ("?", "prompted custom left/right delimiters", ""),
        ("any punct/digit", "pair of that literal char (e.g. ci_ , ci*)", ""),
    ]),
    Section("mini.surround (2nd char after ys{motion}/ds/cs)", [
        ("ysiw)", "wrap word in () — closers = tight pair", ""),
        ("ysiw(", "wrap with padding: ( word )", "openers add inner spaces; ds/cs also eat edge whitespace"),
        ("q", "quotes: ds q deletes nearest quotes, cs q ' changes them to '", "add-side q emits \"\""),
        ("f", "function call: ysiwf prompts name -> name(word); dsf unwraps a call", ""),
        ("t", "tag: yst prompts tag; dst / cst work on nearest tag", ""),
        ("cs)]", "replace: input char then output char, e.g. () -> []", ""),
        ("S (visual)", "surround the selection: S) wraps in (), S( pads", "config"),
        ("yss{char}", "surround the whole line", "config"),
        ("?", "prompted arbitrary left/right pair", ""),
    ]),
    Section("markdown.nvim (markdown buffers)", [
        ("<localleader>l / <localleader>L", "insert list item below / above", "config; buffer-local"),
        ("<localleader>t", "toggle task checkbox (also on a visual range)", "config; buffer-local"),
        ("<localleader>n", "renumber ordered list", "config; buffer-local"),
        ("gs{motion}{style}", "toggle emphasis: i=*italic* b=**bold** s=~~strike~~ c=`code` (e.g. gsiwb)", ""),
        ("gss{style}", "toggle emphasis on the whole line (e.g. gssb)", ""),
        ("gsd{style} / gsc{style}", "delete / change emphasis at cursor", "config remaps"),
        ("gl{motion}", "add link around motion (prompts for URL)", ""),
        ("gx", "follow markdown link under cursor; elsewhere falls back to builtin gx", "buffer-local in markdown"),
        ("]] / [[", "next / previous heading", "buffer-local in markdown"),
        ("]p", "go to parent heading", "]h (config remap) = current heading"),
    ]),
    Section("diffview (inside a Diffview tab)", [
        ("<Tab> / <S-Tab>", "open diff for next / previous file", ""),
        ("<localleader>e / <localleader>b", "focus / toggle the file panel", "config remaps"),
        ("s or - (file panel)", "stage/unstage entry;  S = stage all,  U = unstage all", ""),
        ("X (file panel)", "restore entry to left-side state (discard changes)", ""),
        ("i (file panel)", "toggle list vs tree listing", ""),
        ("[x / ]x", "prev / next merge conflict;  2do/3do = take ours/theirs hunk", "3-way merge view"),
        ("<localleader>c{o,t,b,a}", "conflict: choose ours/theirs/base/all for the hunk;  uppercase = whole file", "config remaps"),
        ("y (file-history panel)", "copy commit hash of entry under cursor", ""),
        ("g?", "per-panel help listing every bind", ""),
    ]),
    Section("undotree (nvim builtin)", [
        (":Undotree", "toggle the undo-tree split for the current buffer", "defines no keys of its own"),
        ("move the cursor", "the row under the cursor is applied live", ""),
    ]),
    Section("grug-far (search/replace buffer)", [
        ("<Tab> / <S-Tab>", "jump between input fields (search/replace/files...)", ""),
        ("<Down> / <Up>", "open next / previous result location in your last window", ""),
        ("<localleader>i", "preview result location in a float", ""),
        ("<localleader>r / <localleader>q", "apply replace all / send results to quickfix", ""),
        ("<localleader>s / <localleader>l", "sync edited result lines back to files: all / current line", ""),
        ("<localleader>t / <localleader>f", "open history / re-run the search", ""),
        ("g? / q", "help / close", ""),
    ]),
    Section("LSP (buffer-local on attach)", [
        ("gd", "go to definition", ""),
        ("K", "hover docs", ""),
        ("gi", "go to implementation", "gri is the builtin twin"),
        ("<leader>rn / <leader>ca", "rename symbol / code action", "grn/gra are the builtin twins"),
    ]),
]


def parse_plugin_defaults(_root: Path) -> ToolContent:
    return ToolContent(
        _PLUGIN_DEFAULTS,
        notes=["Hand-curated from the pinned plugin versions — the one section not parsed from configs."],
    )


# tuicr's built-in keys (0.31); `<leader>` is substituted from its config.
_TUICR_DEFAULTS: list[Section] = [
    Section("start (from the repo root)", [
        ("tuicr", "pick a target: staged, unstaged or commits", ""),
        ("tuicr -w", "review uncommitted changes", ""),
        ("tuicr -r <revset>", "review a commit or range, e.g. -r HEAD", ""),
        ("tuicr -p <path>", "limit any review to one file or directory", ""),
    ]),
    Section("layout", [
        ("<Tab> / <S-Tab>", "cycle focus: files, diff, commits, comments", "absent panels are skipped"),
        ("<leader>h/j/k/l", "move focus left / down / up / right", ""),
        ("<leader>e / <leader>f / <leader>s", "toggle file list / single-file view / commit selector", ""),
        (":diff", "switch side-by-side and unified", ""),
    ]),
    Section("navigate", [
        ("j k / C-d C-u / g G", "scroll / half page / first or last file", ""),
        ("} / {", "next / previous file", ""),
        ("] / [", "next / previous hunk", ""),
        ("m / M", "next / previous comment", ""),
        ("/ then n N", "search the diff", ""),
        ("<CR> / <S-CR>", "diff: expand hidden context (20 lines / all); file list: open dir or jump to file; commits: select only this one", "<Space> toggles in file list and commits"),
        ("<Space>", "collapse / expand the file (diff) or directory (file list)", ""),
        ("o / O", "expand / collapse all directories", ""),
        ("<leader>p / e", "file picker / open the file in $EDITOR", ""),
    ]),
    Section("comment", [
        ("c / C / <leader>c", "comment on line / file / whole review", ""),
        ("v or V, move, c", "comment on a line range", ""),
        ("<Esc> then <Tab>", "cycle the comment type (vim mode: Normal only)", ""),
        ("<C-s> / <CR><CR> (Normal)", "save the comment", "<A-CR> also saves, but AeroSpace grabs alt-enter"),
        ("i / dd", "edit / delete the comment at cursor", ""),
        (":summary", "list every pending comment", ""),
    ]),
    Section("progress and finish", [
        ("r / R", "mark file / hunk reviewed", ""),
        ("( / )", "step through commits one at a time", ""),
        (":w / ZZ", "save review marks / save, copy the review and quit", "comment additions and deletions autosave"),
        (":q / q", "quit; :q refuses with unsaved comment changes, q asks twice", "unsaved r/R marks are dropped"),
        ("?", "every key in the app", ""),
    ]),
]


_TUICR_LEADER_RE = re.compile(r'^leader\s*=\s*"(.)"', re.M)
_TUICR_TYPE_RE = re.compile(r'^\s*\{\s*id\s*=\s*"([^"]+)"', re.M)


def parse_tuicr(root: Path) -> ToolContent:
    config = (root / "tuicr" / ".config" / "tuicr" / "config.toml").read_text()
    leader_match = _TUICR_LEADER_RE.search(config)
    leader = _key_label(leader_match.group(1) if leader_match else ";")
    sections = [
        Section(s.title, [(key.replace("<leader>", leader), action, desc) for key, action, desc in s.rows])
        for s in _TUICR_DEFAULTS
    ]
    notes = ["tuicr's built-in keys, hand-kept for tuicr 0.31; leader and comment types come from its config."]
    if types := _TUICR_TYPE_RE.findall(config):
        notes.append(f"Comment types (first is the default): {', '.join(types)}, then untyped.")
    notes.append('Agent loop: quit tuicr, then tell the agent "I left reviews in tuicr" (tuicr skill).')
    return ToolContent(sections, notes)


PARSERS: list[tuple[str, Callable[[Path], ToolContent]]] = [
    ("tmux", parse_tmux),
    ("herdr", parse_herdr),
    ("shell", parse_shell),
    ("wezterm", parse_wezterm),
    ("aerospace (macOS)", parse_aerospace),
    ("nvim", parse_nvim),
    ("nvim plugin defaults", parse_plugin_defaults),
    ("tuicr", parse_tuicr),
]


def _run_parser(title: str, parser: Callable[[Path], ToolContent], root: Path) -> Tool:
    try:
        content = parser(root)
    except Exception as exc:
        return Tool(title, error=f"{type(exc).__name__}: {exc}")
    sections = [Section(s.title, _collapse_numbered_runs(s.rows)) for s in content.sections]
    return Tool(title, sections, content.notes)


def collect(root: Path) -> list[Tool]:
    return [_run_parser(title, parser, root) for title, parser in PARSERS]


_CSS = """
body { background: #1d2021; color: #ebdbb2; font-family: monospace; margin: 2em auto; max-width: 70em; padding: 0 1em; }
h1 { color: #fabd2f; }
summary { cursor: pointer; list-style-position: outside; }
summary h2, summary h3 { display: inline; }
h2 { color: #8ec07c; }
details.tool { border-bottom: 1px solid #504945; padding: 0.4em 0; }
details.tool > summary { margin-top: 0.4em; }
details.section { margin: 0.3em 0 0.3em 1.5em; }
h3 { color: #83a598; font-size: 1em; }
.count { color: #928374; font-size: 0.85em; }
table { border-collapse: collapse; width: 100%; margin: 0.3em 0 0.8em; }
th, td { text-align: left; padding: 2px 12px 2px 0; vertical-align: top; }
th { color: #928374; font-weight: normal; border-bottom: 1px solid #3c3836; }
td:first-child { color: #fe8019; white-space: nowrap; }
.note { color: #928374; font-size: 0.9em; margin: 0.2em 0 0.2em 1.5em; }
.error { color: #fb4934; }
.bar { display: flex; gap: 0.5em; margin-bottom: 1em; }
#filter { flex: 1; background: #282828; color: #ebdbb2; border: 1px solid #504945; padding: 6px 10px; font-family: monospace; font-size: 1em; }
button { background: #282828; color: #ebdbb2; border: 1px solid #504945; font-family: monospace; cursor: pointer; }
"""

_JS = """
const box = document.getElementById('filter');
const details = [...document.querySelectorAll('details')];
const tools = [...document.querySelectorAll('details.tool')];
const sections = [...document.querySelectorAll('details.section')];
const rows = [...document.querySelectorAll('tbody tr')].map(tr => ({tr, text: tr.textContent.toLowerCase()}));
const setAllOpen = open => details.forEach(d => { d.open = open; });
document.getElementById('expand').addEventListener('click', () => setAllOpen(true));
document.getElementById('collapse').addEventListener('click', () => setAllOpen(false));
const applyFilter = () => {
  const q = box.value.toLowerCase();
  rows.forEach(({tr, text}) => { tr.hidden = q !== '' && !text.includes(q); });
  sections.forEach(d => {
    const matches = [...d.querySelectorAll('tbody tr')].some(tr => !tr.hidden);
    d.hidden = !matches;
    d.open = q !== '' && matches;
  });
  tools.forEach(d => {
    const matches = [...d.querySelectorAll('details.section')].some(s => !s.hidden);
    d.hidden = q !== '' && !matches;
    d.open = q !== '' && matches;
  });
};
box.addEventListener('input', applyFilter);
box.addEventListener('keydown', e => {
  if (e.key === 'Escape') { box.value = ''; applyFilter(); }
});
box.focus();
"""

_COLUMNS_WITH_DESC = ("Key", "Action", "Desc")
_COLUMNS = ("Key", "Action")


def _render_section(section: Section, columns: tuple[str, ...]) -> list[str]:
    title = html.escape(section.title)
    out = [
        "<details class='section'>",
        f"<summary><h3>{title}</h3> <span class='count'>({len(section.rows)})</span></summary>",
        "<table><thead><tr>",
    ]
    out += [f"<th>{html.escape(c)}</th>" for c in columns]
    out.append("</tr></thead><tbody>")
    for row in section.rows:
        cells = "".join(f"<td>{html.escape(c)}</td>" for c in row[: len(columns)])
        out.append(f"<tr>{cells}</tr>")
    out.append("</tbody></table></details>")
    return out


def _render_tool(tool: Tool) -> list[str]:
    out = [f"<details class='tool'><summary><h2>{html.escape(tool.title)}</h2></summary>"]
    if tool.error:
        out.append(f"<p class='note error'>parse failed: {html.escape(tool.error)}</p>")
    out += [f"<p class='note'>{html.escape(note)}</p>" for note in tool.notes]
    has_desc = any(desc for s in tool.sections for _, _, desc in s.rows)
    for section in tool.sections:
        out += _render_section(section, _COLUMNS_WITH_DESC if has_desc else _COLUMNS)
    out.append("</details>")
    return out


def render(tools: list[Tool]) -> str:
    parts = [
        "<!doctype html><html><head><meta charset='utf-8'>",
        "<title>dotfiles cheatsheet</title>",
        f"<style>{_CSS}</style></head><body>",
        "<h1>dotfiles cheatsheet</h1>",
        "<div class='bar'><input id='filter' type='text' placeholder='filter keybinds... (Esc clears)'>",
        "<button id='expand'>expand all</button><button id='collapse'>collapse all</button></div>",
    ]
    for tool in tools:
        parts += _render_tool(tool)
    parts.append(f"<script>{_JS}</script></body></html>")
    return "\n".join(parts)


def build_page() -> str:
    return render(collect(repo_root()))


def serve(port: int) -> None:
    # Imported here: http.server pulls in email/ssl and adds ~20 ms to every non-serve run.
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args) -> None:
            pass

        def do_GET(self) -> None:
            if self.path != "/":
                self.send_error(404)
                return
            body = build_page().encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"serving on http://localhost:{port}", file=sys.stderr)
    server.serve_forever()


def write_cache() -> Path:
    cache_dir = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
    cache_dir.mkdir(parents=True, exist_ok=True)
    out = cache_dir / "cheatsheet.html"
    out.write_text(build_page())
    return out


def main() -> None:
    ap = argparse.ArgumentParser(description="dotfiles keybind cheatsheet")
    ap.add_argument("--serve", action="store_true", help="run a live HTTP server")
    ap.add_argument("--port", type=int, default=30000)
    ap.add_argument("--dump", action="store_true", help="print HTML to stdout and exit")
    args = ap.parse_args()

    if args.dump:
        print(build_page())
    elif args.serve:
        serve(args.port)
    else:
        print(write_cache().as_uri())


if __name__ == "__main__":
    main()
