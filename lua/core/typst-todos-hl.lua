-- Typst #todo / #flag buffer highlighting (mirrors @local/margin-todos 6-tag palette
-- and VimTeX's pastel proofreading highlights). Uses extmarks so multi-line calls
-- and balanced [...] blocks highlight accurately above Treesitter.

local M = {}

local NS = vim.api.nvim_create_namespace("typst_todos_hl")

-- 7-tag editorial palette aligned with VimTeX (\edit, \add, \tighten, \clarify,
-- \checkref, \verify, \delete), plus same-hue aliases for Action/Reframe/Citation/Check/Cut.
local PALETTE_LIGHT = {
	Edit     = { fg = "#8f2d1c", bg = "#fae8e4" }, -- red (\edit)
	Action   = { fg = "#8f2d1c", bg = "#fae8e4" }, -- alias -> Edit
	Add      = { fg = "#2a592c", bg = "#e6f2e6" }, -- green (\add)
	Tighten  = { fg = "#7d430e", bg = "#faefe2" }, -- amber (\tighten)
	Reframe  = { fg = "#7d430e", bg = "#faefe2" }, -- alias -> Tighten
	Clarify  = { fg = "#1d4369", bg = "#e5eff8" }, -- blue (\clarify)
	Code     = { fg = "#1d4369", bg = "#e5eff8" }, -- alias -> Clarify
	Ref      = { fg = "#14544c", bg = "#e3f3f0" }, -- teal (\checkref)
	Citation = { fg = "#14544c", bg = "#e3f3f0" }, -- alias -> Ref
	Verify   = { fg = "#55316b", bg = "#f1eaf6" }, -- purple (\verify)
	Check    = { fg = "#55316b", bg = "#f1eaf6" }, -- alias -> Verify
	Delete   = { fg = "#3f474f", bg = "#eceff2" }, -- grey (\delete)
	Cut      = { fg = "#3f474f", bg = "#eceff2" }, -- alias -> Delete
}

local PALETTE_DARK = {
	Edit     = { fg = "#f0a090", bg = "#3d221e" },
	Action   = { fg = "#f0a090", bg = "#3d221e" },
	Add      = { fg = "#9cd69f", bg = "#1f3320" },
	Tighten  = { fg = "#ebbf8a", bg = "#3b2d1b" },
	Reframe  = { fg = "#ebbf8a", bg = "#3b2d1b" },
	Clarify  = { fg = "#99c2e8", bg = "#1e2e3d" },
	Code     = { fg = "#99c2e8", bg = "#1e2e3d" },
	Ref      = { fg = "#8ad6cb", bg = "#1b3430" },
	Citation = { fg = "#8ad6cb", bg = "#1b3430" },
	Verify   = { fg = "#cfa9e6", bg = "#30223a" },
	Check    = { fg = "#cfa9e6", bg = "#30223a" },
	Delete   = { fg = "#b4bec7", bg = "#2a2f35" },
	Cut      = { fg = "#b4bec7", bg = "#2a2f35" },
}

local function hl_group_for(tag)
	if PALETTE_LIGHT[tag] then
		return "TypstTodo" .. tag
	end
	return "TypstTodoAction"
end

function M.apply_highlights()
	local pal = (vim.o.background == "dark") and PALETTE_DARK or PALETTE_LIGHT
	for tag, colors in pairs(pal) do
		-- Keep default combine behaviour so Visual selection paints cleanly over fills.
		pcall(vim.api.nvim_set_hl, 0, "TypstTodo" .. tag, {
			fg = colors.fg,
			bg = colors.bg,
			bold = false,
		})
	end
end

local function skip_string(text, pos)
	local i = pos + 1
	local n = #text
	while i <= n do
		local ch = text:sub(i, i)
		if ch == "\\" then
			i = i + 2
		elseif ch == '"' then
			return i + 1
		else
			i = i + 1
		end
	end
	return n + 1
end

local function match_balanced(text, pos, open_ch, close_ch)
	if pos > #text or text:sub(pos, pos) ~= open_ch then
		return nil, pos
	end
	local depth = 0
	local i = pos
	local n = #text
	while i <= n do
		local ch = text:sub(i, i)
		if ch == '"' then
			i = skip_string(text, i)
		else
			if ch == open_ch then
				depth = depth + 1
			elseif ch == close_ch then
				depth = depth - 1
				if depth == 0 then
					return text:sub(pos + 1, i - 1), i + 1
				end
			end
			i = i + 1
		end
	end
	return nil, pos
end

local function offset_to_row_col(line_starts, offset)
	-- Binary search for 0-based (row, col) given 1-based byte offset in joined text
	local lo, hi = 1, #line_starts
	while lo < hi do
		local mid = math.floor((lo + hi + 1) / 2)
		if line_starts[mid] <= offset then
			lo = mid
		else
			hi = mid - 1
		end
	end
	return lo - 1, offset - line_starts[lo]
end

function M.refresh(bufnr)
	bufnr = bufnr or vim.api.nvim_get_current_buf()
	if not vim.api.nvim_buf_is_valid(bufnr) then
		return
	end
	local ft = vim.bo[bufnr].filetype
	if ft ~= "typst" and ft ~= "typ" then
		return
	end

	vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)

	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
	if #lines == 0 then
		return
	end

	-- Track fenced code blocks per line so we skip code listings
	local fence_line = {}
	local in_fence = false
	for idx, l in ipairs(lines) do
		if l:match("^%s*```") then
			in_fence = not in_fence
			fence_line[idx] = true
		elseif in_fence then
			fence_line[idx] = true
		end
	end

	local line_starts = {}
	local pos_acc = 1
	for idx, l in ipairs(lines) do
		line_starts[idx] = pos_acc
		pos_acc = pos_acc + #l + 1
	end
	local text = table.concat(lines, "\n")
	local n = #text
	local i = 1

	while i <= n do
		local sf = text:find("#flag%s*[%[(]", i)
		local st = text:find("#todo%s*[%[(]", i)
		local s, kind
		if sf and (not st or sf < st) then
			s, kind = sf, "flag"
		elseif st then
			s, kind = st, "todo"
		else
			break
		end

		local start_row = select(1, offset_to_row_col(line_starts, s))
		if fence_line[start_row + 1] then
			i = s + #kind + 1
		else
			local j = s + #kind + 1
			while j <= n and text:sub(j, j):match("[ \t]") do
				j = j + 1
			end

			local args_str = ""
			if j <= n and text:sub(j, j) == "(" then
				local inner, next_j = match_balanced(text, j, "(", ")")
				if inner then
					args_str = inner
					j = next_j
					while j <= n and text:sub(j, j):match("[ \t]") do
						j = j + 1
					end
				end
			end

			local has_brackets = false
			if j <= n and text:sub(j, j) == "[" then
				local _, next_j = match_balanced(text, j, "[", "]")
				if next_j > j then
					has_brackets = true
					j = next_j
					-- Support 2-arg `#todo[prose][note]` and `#todo("Tag")[prose][note]`
					local k = j
					while k <= n and text:sub(k, k):match("[ \t]") do
						k = k + 1
					end
					if kind == "todo" and k <= n and text:sub(k, k) == "[" then
						local _, next_k = match_balanced(text, k, "[", "]")
						if next_k > k then
							j = next_k
						end
					end
				end
			end

			local end_offset = math.max(s, j - 1)
			local tag = args_str:match('tag%s*:%s*"([^"]*)"')
			if not tag and has_brackets then
				tag = args_str:match('^%s*"([^"]*)"')
			end
			tag = tag or "Action"
			local hl = hl_group_for(tag)

			local r1, c1 = offset_to_row_col(line_starts, s)
			local r2, c2 = offset_to_row_col(line_starts, end_offset + 1)

			pcall(vim.api.nvim_buf_set_extmark, bufnr, NS, r1, c1, {
				end_row = r2,
				end_col = c2,
				hl_group = hl,
				priority = 120,
			})

			i = math.max(s + #kind + 1, j)
		end
	end
end

function M.setup()
	M.apply_highlights()

	local grp = vim.api.nvim_create_augroup("TypstTodosHighlight", { clear = true })
	vim.api.nvim_create_autocmd({ "FileType", "BufEnter", "BufWritePost", "InsertLeave", "TextChanged" }, {
		group = grp,
		pattern = { "*.typ", "typst", "typ" },
		callback = function(args)
			M.refresh(args.buf)
		end,
	})
	vim.api.nvim_create_autocmd({ "ColorScheme", "OptionSet" }, {
		group = grp,
		pattern = { "*", "background" },
		callback = function()
			vim.defer_fn(function()
				M.apply_highlights()
				for _, buf in ipairs(vim.api.nvim_list_bufs()) do
					if vim.api.nvim_buf_is_loaded(buf) then
						M.refresh(buf)
					end
				end
			end, 30)
		end,
	})
end

return M
