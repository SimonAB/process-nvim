-- Configuration for OmniWM
-- Apply the supplied light and dark palettes and refresh them on SIGUSR1.

local M = {}
local events = vim.api.nvim_create_augroup("OmniWM", { clear = true })

local palettes = {
	light = {
		base00 = "#fff7ff",
		base01 = "#f3ebf4",
		base02 = "#ede6ee",
		base03 = "#6f6973",
		base04 = "#4a454e",
		base05 = "#1d1a20",
		base06 = "#1d1a20",
		base07 = "#1d1a20",
		base08 = "#ba1a1a",
		base09 = "#a62e30",
		base0A = "#655a6f",
		base0B = "#6c538c",
		base0C = "#69567f",
		base0D = "#80525a",
		base0E = "#8672a1",
		base0F = "#9e1616",
		bg = "#fff7ff",
		surface = "#f3ebf4",
		text = "#1d1a20",
		accent = "#6c538c",
		secondary = "#655a6f",
		tertiary = "#80525a",
		error = "#ba1a1a",
		red = "#ba1a1a",
		green = "#6c538c",
		yellow = "#655a6f",
		blue = "#80525a",
		magenta = "#8672a1",
		cyan = "#69567f",
	},
	dark = {
		base00 = "#151218",
		base01 = "#211e24",
		base02 = "#2c292f",
		base03 = "#958e99",
		base04 = "#ccc4cf",
		base05 = "#e8e0e8",
		base06 = "#e8e0e8",
		base07 = "#e8e0e8",
		base08 = "#ffb4ab",
		base09 = "#fab5b3",
		base0A = "#cfc1da",
		base0B = "#d8bafb",
		base0C = "#d4c7dd",
		base0D = "#f2b7c0",
		base0E = "#ddc2fb",
		base0F = "#f8d7dc",
		bg = "#151218",
		surface = "#211e24",
		text = "#e8e0e8",
		accent = "#d8bafb",
		secondary = "#cfc1da",
		tertiary = "#f2b7c0",
		error = "#ffb4ab",
		red = "#ffb4ab",
		green = "#d8bafb",
		yellow = "#cfc1da",
		blue = "#f2b7c0",
		magenta = "#ddc2fb",
		cyan = "#d4c7dd",
	},
}

local state = _G.omniwm_state or {}
_G.omniwm_state = state

local see_through = {
	"Normal", "NormalNC", "SignColumn", "EndOfBuffer", "LineNr", "FoldColumn",
	"NormalFloat", "FloatBorder",
	"CursorLineNr", "CursorLineSign", "CursorLineFold",
}

local function picker_highlights(c)
	return {
		TelescopeNormal = { link = "NormalFloat" },
		TelescopeBorder = { link = "FloatBorder" },
		TelescopeTitle = { fg = c.bg, bg = c.base0D, bold = true },
		TelescopePromptPrefix = { fg = c.base0D },
		TelescopeSelection = { link = "CursorLine" },
		TelescopeMatching = { fg = c.base0A, bold = true },
		MiniPickNormal = { link = "NormalFloat" },
		MiniPickBorder = { link = "FloatBorder" },
		MiniPickBorderText = { fg = c.base0D, bold = true },
		MiniPickPrompt = { fg = c.base05 },
		MiniPickMatchCurrent = { link = "CursorLine" },
		MiniPickMatchRanges = { fg = c.base0A, bold = true },
	}
end

local function apply(opts)
	local background = vim.o.background
	local colors = palettes[background] or palettes.dark
	state.active = true
	state.background = background

	local scheme = {}
	for name, value in pairs(colors) do
		if name:match("^base0%x$") then
			scheme[name] = value
		end
	end
	-- This configuration already ships mini.nvim with a Base16 renderer.
	local has_base16, renderer = pcall(require, "base16-colorscheme")
	if not has_base16 then
		local ok, mini = pcall(require, "mini.base16")
		if not ok then
			error("OmniWM needs mini.base16 or base16-colorscheme")
		end
		renderer = mini
	end
	local announced = false
	local watch = vim.api.nvim_create_autocmd("ColorScheme", {
		group = events,
		once = true,
		callback = function()
			announced = true
		end,
	})
	local ok, err = pcall(renderer.setup, has_base16 and scheme or { palette = scheme })
	pcall(vim.api.nvim_del_autocmd, watch)
	if not ok then
		error(err, 0)
	end
	if vim.o.background ~= background then
		vim.o.background = background
	end

	for group, spec in pairs(picker_highlights(colors)) do
		vim.api.nvim_set_hl(0, group, spec)
	end
	if opts.transparent then
		for _, group in ipairs(see_through) do
			local spec = vim.api.nvim_get_hl(0, { name = group, link = false })
			spec.bg, spec.ctermbg = nil, nil
			vim.api.nvim_set_hl(0, group, spec)
		end
	end

	vim.g.colors_name = "omniwm"
	if not announced then
		vim.api.nvim_exec_autocmds("ColorScheme", { pattern = "omniwm", modeline = false })
	end
	vim.api.nvim_exec_autocmds("User", { pattern = "OmniWMColors", modeline = false, data = vim.deepcopy(colors) })
end

---Apply the palette for the active background.
---@param opts? {transparent?: boolean}
function M.setup(opts)
	if state.busy then
		return
	end
	if opts ~= nil then
		state.opts = opts
	end
	state.busy = true
	local ok, problem = pcall(apply, state.opts or {})
	state.busy = false
	if not ok then
		error(problem, 0)
	end
end

local function reapply()
	if not state.active then
		return
	end
	local current = vim.g.colors_name
	if current ~= nil and current ~= "omniwm" then
		return
	end
	package.loaded["omniwm"] = nil
	local ok, omniwm = pcall(require, "omniwm")
	if ok then
		ok, omniwm = pcall(omniwm.setup)
	end
	if not ok then
		vim.notify(tostring(omniwm), vim.log.levels.WARN)
	end
end

vim.api.nvim_create_autocmd("Signal", { group = events, pattern = "SIGUSR1", callback = reapply })
vim.api.nvim_create_autocmd("OptionSet", {
	group = events,
	pattern = "background",
	callback = function()
		if state.background ~= vim.o.background then
			reapply()
		end
	end,
})

return M
