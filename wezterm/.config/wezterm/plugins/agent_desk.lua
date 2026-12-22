local wezterm = require("wezterm")
local keys = require("shivam.keys")

local M = {}
local mac = wezterm.target_triple:find("apple-darwin", 1, true)
local bin = mac and "/opt/homebrew/bin/" or ""
local editor = { bin .. "nvim", "." }
local python = wezterm.home_dir .. "/.local/bin/python3.14"

local function projects()
	local result = {}
	local function add(name, repo)
		local path = wezterm.home_dir .. "/shivam/" .. repo
		if #wezterm.glob(path) == 0 then
			return
		end
		local windows = { { name = "edit", args = editor }, { name = "shell" } }
		table.insert(result, {
			name = name,
			path = path,
			templates = { { name = repo .. "-dev", windows = windows } },
		})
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

function M.apply(config)
	local ok, desk = pcall(wezterm.plugin.require, "https://github.com/shivamshivanshu/wezterm-agent-desk")
	if not ok then
		wezterm.log_warn("Agent Desk unavailable: " .. tostring(desk))
		return
	end

	desk.apply_to_config(config, {
		keys = keys.agent_desk,
		projects = projects(),
		connections = { { name = "mucs", target = "sshivans@sshivans-mucs" } },
		agents = {
			{ name = "Claude", kind = "claude", args = alias_command("CC"), resume = { "--resume" } },
			{ name = "Codex", kind = "codex", args = alias_command("CX"), resume = { "resume" } },
		},
		python = #wezterm.glob(python) > 0 and python or bin .. "python3",
		tmux = bin .. "tmux",
		editor = editor,
		tuicr = mac and wezterm.home_dir .. "/.cargo/bin/tuicr" or "tuicr",
	})
end

return M
