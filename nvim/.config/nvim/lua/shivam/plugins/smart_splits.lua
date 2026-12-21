local function nav(key, dir)
	return {
		key,
		function()
			require("smart-splits")["move_cursor_" .. dir]()
		end,
		desc = "Tmux nav " .. dir,
	}
end

-- AeroSpace owns <A-hjkl> on macOS, so resizing lives on Alt+arrows
local function resize(key, dir)
	return {
		key,
		function()
			require("smart-splits")["resize_" .. dir]()
		end,
		desc = "Resize split " .. dir,
	}
end

local backend
if vim.env.TMUX then
	backend = "smart-splits-backend-tmux"
elseif vim.env.HERDR_PANE_ID then
	backend = "smart-splits-backend-herdr"
end

return {
	"mrjones2014/smart-splits.nvim",
	-- eager: must set @pane-is-vim at startup, before any nav key arrives from tmux
	lazy = false,
	dependencies = { "smart-splits-nvim/backend-tmux", "adriankarlen/smart-splits-backend-herdr" },
	opts = { mux = { backend = backend } },
	keys = {
		nav("<c-h>", "left"),
		nav("<c-j>", "down"),
		nav("<c-k>", "up"),
		nav("<c-l>", "right"),
		resize("<A-Left>", "left"),
		resize("<A-Down>", "down"),
		resize("<A-Up>", "up"),
		resize("<A-Right>", "right"),
		{
			"<c-\\>",
			function()
				-- smart-splits has no tmux fallback for "previous"; mirror
				-- vim-tmux-navigator: prior nvim window, else last tmux pane
				local win = vim.api.nvim_get_current_win()
				vim.cmd.wincmd("p")
				if vim.api.nvim_get_current_win() == win and vim.env.TMUX then
					vim.system({ "tmux", "select-pane", "-l" })
				end
			end,
			desc = "Tmux nav previous",
		},
	},
}
