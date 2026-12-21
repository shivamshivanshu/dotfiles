local wezterm = require("wezterm")
local config = wezterm.config_builder and wezterm.config_builder() or {}

require("shivam.appearance").apply(config)
require("shivam.options").apply(config)
local keys = require("shivam.keys")
keys.apply(config)

local ok, desk = pcall(wezterm.plugin.require, "https://github.com/shivamshivanshu/wezterm-agent-desk")
if ok then
	local projects = { { name = "Dotfiles", path = wezterm.home_dir .. "/shivam/dotfiles" } }
	local checkout = wezterm.home_dir .. "/shivam/wezterm-agent-desk"
	if #wezterm.glob(checkout) > 0 then
		table.insert(projects, { name = "Agent Desk", path = checkout })
	end

	local mac = wezterm.target_triple:find("apple-darwin", 1, true)
	local bin = mac and "/opt/homebrew/bin/" or ""
	desk.apply_to_config(config, {
		keys = keys.agent_desk,
		projects = projects,
		connections = { { name = "mucs", target = "sshivans@sshivans-mucs" } },
		agents = {
			{ name = "Claude", kind = "claude", args = { bin .. "imc-claude" }, resume = { "--resume" } },
			{ name = "Codex", kind = "codex", args = { bin .. "imc-codex" }, resume = { "resume" } },
		},
		python = bin .. "python3",
		tmux = bin .. "tmux",
		editor = { bin .. "nvim", "." },
		tuicr = mac and wezterm.home_dir .. "/.cargo/bin/tuicr" or "tuicr",
	})
else
	wezterm.log_warn("Agent Desk unavailable: " .. tostring(desk))
end

return config
