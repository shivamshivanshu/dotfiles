local wezterm = require("wezterm")
local config = wezterm.config_builder and wezterm.config_builder() or {}

require("shivam.appearance").apply(config)
require("shivam.options").apply(config)
require("shivam.keys").apply(config)

if wezterm.GLOBAL.agent_desk_trial then
	local root = wezterm.home_dir .. "/shivam/wezterm-agent-desk"
	local desk = dofile(root .. "/plugin/init.lua")
	desk.apply_to_config(config, {
		root = root,
		keys = { zen = false },
		projects = {
			{ name = "Dotfiles", path = wezterm.home_dir .. "/shivam/dotfiles" },
			{ name = "Agent Desk", path = root },
		},
		connections = { { name = "mucs", target = "sshivans@sshivans-mucs" } },
		agents = {
			{ name = "Claude", kind = "claude", args = { "/opt/homebrew/bin/imc-claude" }, resume = { "--resume" } },
			{ name = "Codex", kind = "codex", args = { "/opt/homebrew/bin/imc-codex" }, resume = { "resume" } },
		},
		python = "/opt/homebrew/bin/python3",
		tmux = "/opt/homebrew/bin/tmux",
		editor = { "/opt/homebrew/bin/nvim", "." },
		tuicr = wezterm.home_dir .. "/.cargo/bin/tuicr",
	})
end

return config
