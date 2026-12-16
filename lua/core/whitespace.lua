-- =============================================================================
-- WHITESPACE
-- PURPOSE: Show hidden characters (spaces, tabs, line ends) in light colours
-- derived from the active colourscheme, with a toggle for noisy moments.
-- =============================================================================

local Whitespace = {}

-- Characters drawn for invisible text. `space` covers every space, so `lead`
-- and `trail` would be redundant.
local LISTCHARS = {
	tab = "→ ",
	space = "·",
	nbsp = "␣",
	eol = "↵",
	extends = "›",
	precedes = "‹",
}

-- Share of the text colour kept when blending towards the background. Lower is
-- fainter; this keeps the marks visible but well below the prose. Dark themes
-- need a larger share because dark text-on-black contrast falls off faster.
local FOREGROUND_SHARE = { light = 0.16, dark = 0.28 }

local is_enabled = true

---Split a 24-bit colour into its channels.
---@param colour integer
---@return integer red
---@return integer green
---@return integer blue
local function split_channels(colour)
	return bit.rshift(bit.band(colour, 0xFF0000), 16),
		bit.rshift(bit.band(colour, 0x00FF00), 8),
		bit.band(colour, 0x0000FF)
end

---Read a numeric highlight colour attribute, if the group defines one.
---@param group string
---@param attribute "fg"|"bg"
---@return integer|nil
local function get_hl_colour(group, attribute)
	local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = group, link = false })
	if ok and hl and type(hl[attribute]) == "number" then
		return hl[attribute]
	end
	return nil
end

---Blend a foreground colour towards a background colour.
---@param foreground integer
---@param background integer
---@param share number Share of the foreground retained (0 to 1)
---@return string hex
local function blend_colours(foreground, background, share)
	local fg_r, fg_g, fg_b = split_channels(foreground)
	local bg_r, bg_g, bg_b = split_channels(background)
	local function mix(fg_channel, bg_channel)
		return math.floor(fg_channel * share + bg_channel * (1 - share) + 0.5)
	end
	return string.format("#%02x%02x%02x", mix(fg_r, bg_r), mix(fg_g, bg_g), mix(fg_b, bg_b))
end

---Relative brightness of a colour, from 0 (black) to 1 (white).
---@param colour integer
---@return number
local function get_luminance(colour)
	local red, green, blue = split_channels(colour)
	return (0.2126 * red + 0.7152 * green + 0.0722 * blue) / 255
end

---Terminal default colours reported over OSC 10 and 11, as numbers.
---Transparent themes leave `Normal` without colours, so the terminal's own
---background is the only reliable answer to "what are the marks drawn on?".
---@type { foreground: integer|nil, background: integer|nil }
local terminal = {}

---Ask the terminal for its default foreground and background colours.
---Replies arrive asynchronously as `TermResponse` events.
---@return nil
local function query_terminal_colours()
	local terminator = "\27\\"
	pcall(vim.api.nvim_chan_send, vim.v.stderr, "\27]11;?" .. terminator .. "\27]10;?" .. terminator)
end

---Apply light, theme-matched colours to the hidden-character groups.
---The text and background come from `Normal` when it defines them, otherwise
---from the terminal. Light or dark is judged from the background's brightness,
---not 'background', which can disagree with a transparent terminal.
---@return nil
function Whitespace.apply_highlights()
	local text = get_hl_colour("Normal", "fg") or terminal.foreground or get_hl_colour("Comment", "fg")
	if not text then
		return
	end
	local background = get_hl_colour("Normal", "bg") or terminal.background
	if not background then
		-- No terminal reply: assume the text contrasts with its background.
		background = get_luminance(text) > 0.5 and 0x000000 or 0xFFFFFF
	end
	local is_light = get_luminance(background) > 0.5
	local hex = blend_colours(text, background, is_light and FOREGROUND_SHARE.light or FOREGROUND_SHARE.dark)

	-- `Whitespace` colours tab, space and nbsp; `NonText` colours eol, extends
	-- and precedes, so both must match for a uniform look.
	pcall(vim.api.nvim_set_hl, 0, "Whitespace", { fg = hex })
	pcall(vim.api.nvim_set_hl, 0, "NonText", { fg = hex })
end

---Whether a window should never show hidden characters.
---Special buffers (dashboard, trees, terminals, help) and floats stay clean.
---@param win integer
---@return boolean
local function is_special_window(win)
	local bufnr = vim.api.nvim_win_get_buf(win)
	if vim.bo[bufnr].buftype ~= "" then
		return true
	end
	return vim.api.nvim_win_get_config(win).relative ~= ""
end

---Set 'list' for one window according to the toggle and the window type.
---@param win integer
---@return nil
local function apply_to_window(win)
	if not vim.api.nvim_win_is_valid(win) then
		return
	end
	vim.wo[win].list = is_enabled and not is_special_window(win)
end

---Apply the current state to every open window.
---@return nil
local function apply_to_all_windows()
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		apply_to_window(win)
	end
end

---Toggle hidden characters on or off for all windows.
---@return nil
function Whitespace.toggle()
	is_enabled = not is_enabled
	apply_to_all_windows()
	vim.notify("Hidden characters " .. (is_enabled and "shown" or "hidden"), vim.log.levels.INFO)
end

---Configure 'listchars' and keep windows in sync with the toggle.
---@return nil
function Whitespace.setup()
	local listchars = {}
	for name, char in pairs(LISTCHARS) do
		table.insert(listchars, name .. ":" .. char)
	end
	table.sort(listchars)
	vim.opt.listchars = table.concat(listchars, ",")

	local group = vim.api.nvim_create_augroup("WhitespaceVisibility", { clear = true })

	-- Plugins set 'buftype' and float configuration after the window opens, so
	-- defer the check until the window is fully described.
	vim.api.nvim_create_autocmd({ "WinNew", "WinEnter", "BufWinEnter", "FileType", "TermOpen" }, {
		group = group,
		desc = "Hide hidden characters in special windows",
		callback = function()
			local win = vim.api.nvim_get_current_win()
			vim.schedule(function()
				apply_to_window(win)
			end)
		end,
	})

	vim.api.nvim_create_autocmd("ColorScheme", {
		group = group,
		desc = "Recolour hidden characters for the new colourscheme",
		callback = function()
			Whitespace.apply_highlights()
			query_terminal_colours()
		end,
	})

	vim.api.nvim_create_autocmd("TermResponse", {
		group = group,
		desc = "Learn the terminal's default colours for hidden characters",
		callback = function(event)
			local sequence = event.data and event.data.sequence
			if type(sequence) ~= "string" then
				return
			end
			local kind, red, green, blue = sequence:match("\27%]1([01]);rgb:(%x+)/(%x+)/(%x+)")
			if not kind then
				return
			end
			-- Components carry 1-4 hex digits; scale each to 0-255.
			local function channel(digits)
				return math.floor(tonumber(digits, 16) / (16 ^ #digits - 1) * 255 + 0.5)
			end
			local colour = channel(red) * 0x10000 + channel(green) * 0x100 + channel(blue)
			terminal[kind == "1" and "background" or "foreground"] = colour
			vim.schedule(Whitespace.apply_highlights)
		end,
	})

	-- The terminal theme can change without Neovim being told, so ask again on focus.
	vim.api.nvim_create_autocmd({ "FocusGained", "VimResume" }, {
		group = group,
		desc = "Re-query terminal colours for hidden characters",
		callback = query_terminal_colours,
	})

	apply_to_all_windows()
	Whitespace.apply_highlights()
	query_terminal_colours()
end

return Whitespace
