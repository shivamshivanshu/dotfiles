local wezterm = require("wezterm")
local keys = require("shivam.keys")

local M = {}
local mac = wezterm.target_triple:find("apple-darwin", 1, true)
local bin = mac and "/opt/homebrew/bin/" or ""
local editor = { bin .. "nvim", "." }
local python = wezterm.home_dir .. "/.local/bin/python3.14"

local workspace = wezterm.home_dir .. "/shivam"
local checkout = workspace .. "/wezterm-agent-desk"
local windows = { { name = "edit", args = editor }, { name = "shell" } }

local function projects(legacy)
	local result = {}
	local function add(name, repo)
		local path = workspace .. "/" .. repo
		if #wezterm.glob(path) == 0 then
			return
		end
		local project = { name = name, path = path }
		if legacy then
			project.templates = { { name = repo .. "-dev", windows = windows } }
		end
		table.insert(result, project)
	end

	add("Dotfiles", "dotfiles")
	add("Agent Desk", "wezterm-agent-desk")
	add("Agent Monitor", "tmux-agent-monitor")
	return result
end

local function alias_command(name)
	local command = ('alias %s >/dev/null || { print -u2 "Missing alias $0"; exit 127; }; %s "$@"'):format(name, name)
	return { "/bin/zsh", "-ic", command, name }
end

local function load_desk()
	if #wezterm.glob(checkout .. "/plugin/catalog.lua") > 0 then
		return dofile(checkout .. "/plugin/init.lua"), checkout
	end
	return wezterm.plugin.require("https://github.com/shivamshivanshu/wezterm-agent-desk")
end

function M.apply(config)
	local ok, desk, root = pcall(load_desk)
	if not ok then
		wezterm.log_warn("Agent Desk unavailable: " .. tostring(desk))
		return
	end

	local options = {
		keys = keys.agent_desk,
		projects = projects(root == nil),
		connections = { { name = "mucs", target = "sshivans@sshivans-mucs" } },
		agents = {
			{ name = "Claude", kind = "claude", args = alias_command("CC"), resume = { "--resume" } },
			{ name = "Codex", kind = "codex", args = alias_command("CX"), resume = { "resume" } },
		},
		python = #wezterm.glob(python) > 0 and python or bin .. "python3",
		tmux = bin .. "tmux",
		editor = editor,
		tuicr = mac and wezterm.home_dir .. "/.cargo/bin/tuicr" or "tuicr",
	}
	if root then
		options.root = root
		options.project_discovery = { roots = { workspace }, include_worktrees = true }
		options.default_templates = { { name = "{repo}-dev", windows = windows } }
		options.menu = { hide_unavailable = true }
	end
	desk.apply_to_config(config, options)
end

return M
