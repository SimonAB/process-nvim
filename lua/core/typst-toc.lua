-- Typst Table of Contents & TODO/Flag sidebar (<localleader>tt)
-- Mirrors VimTeX's TOC workflow: lists document headings alongside #flag / #todo
-- items in document order, with jump-to-line navigation and a TODOs-only filter.

local M = {}

local TOC_BUF_NAME = "Typst TOC"
local NS = vim.api.nvim_create_namespace("typst_toc")

local TAG_HL = {
	Edit = "TypstTodoEdit",
	Action = "TypstTodoAction",
	Add = "TypstTodoAdd",
	Tighten = "TypstTodoTighten",
	Reframe = "TypstTodoReframe",
	Clarify = "TypstTodoClarify",
	Code = "TypstTodoCode",
	Ref = "TypstTodoRef",
	Citation = "TypstTodoCitation",
	Verify = "TypstTodoVerify",
	Check = "TypstTodoCheck",
	Delete = "TypstTodoDelete",
	Cut = "TypstTodoCut",
}

local function extract_quoted(chunk, key)
	-- Matches `key: "..."` (handling escaped quotes)
	local val = chunk:match(key .. '%s*:%s*"([^"]*)"')
	return val
end

local function extract_bracket_summary(chunk)
	-- For 2-arg `#todo[prose][note]`, prefer the second [...] (the margin note);
	-- otherwise fall back to the first [...] or ("...") snippet.
	local first, second = chunk:match("%[(.-)%]%s*%[(.-)%]")
	local body = second or chunk:match("%[(.-)%]")
	if not body then
		body = chunk:match('%(%s*"([^"]*)"%s*%)')
	end
	if not body then
		return nil
	end
	body = body:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
	if #body > 68 then
		body = body:sub(1, 65) .. "..."
	end
	return body
end

local function parse_buffer(bufnr)
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
	local items = {}
	local in_fence = false
	local todo_n = 0

	for lnum, line in ipairs(lines) do
		if line:match("^%s*```") then
			in_fence = not in_fence
		elseif not in_fence then
			-- Headings: `= Title`, `== Sub`, `=== Subsub`
			local eqs, title = line:match("^(=+)%s+(.+)$")
			if eqs and title then
				title = title:gsub("%s*<[^>]+>%s*$", ""):gsub("%s+$", "")
				table.insert(items, {
					kind = "heading",
					level = #eqs,
					lnum = lnum,
					col = 0,
					text = title,
				})
			end

			-- All #flag(...) and #todo(...) calls on this line
			local search_from = 1
			while true do
				local s, e, kind = line:find("#(flag|todo)", search_from)
				if not s then
					-- Lua patterns don't support alternation; check both explicitly
					local sf = line:find("#flag%s*[%[(]", search_from)
					local st = line:find("#todo%s*[%[(]", search_from)
					if sf and (not st or sf < st) then
						s, kind = sf, "flag"
					elseif st then
						s, kind = st, "todo"
					else
						break
					end
				end

				-- Grab a small multi-line window (up to 6 lines) to parse arguments cleanly
				local window = line:sub(s)
				for k = 1, 5 do
					if lines[lnum + k] then
						window = window .. " " .. lines[lnum + k]
					end
				end

				todo_n = todo_n + 1
				local tag = extract_quoted(window, "tag")
					or window:match('^#todo%s*%(%s*"([^"]*)"%s*[,)]')
					or "Action"
				local summary = extract_quoted(window, "title")
					or extract_quoted(window, "note")
					or extract_bracket_summary(window)
					or ("(" .. kind .. ")")
				if #summary > 68 then
					summary = summary:sub(1, 65) .. "..."
				end

				table.insert(items, {
					kind = kind,
					n = todo_n,
					tag = tag,
					lnum = lnum,
					col = s - 1,
					text = summary,
				})

				search_from = s + #kind + 1
			end
		end
	end

	return items
end

local function find_toc_win()
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		local buf = vim.api.nvim_win_get_buf(win)
		if vim.b[buf].typst_toc_window then
			return win, buf
		end
	end
	return nil, nil
end

local function render_toc(toc_buf, src_buf, todos_only)
	local all_items = parse_buffer(src_buf)
	local visible = {}
	for _, item in ipairs(all_items) do
		if not todos_only or item.kind ~= "heading" then
			table.insert(visible, item)
		end
	end

	local mode_label = todos_only and "TODOs & Flags only" or "Headings + TODOs"
	local nbsp = "\u{00A0}"
	local out = {
		"Typst TOC (" .. mode_label .. ")",
		table.concat({
			"[CR]" .. nbsp .. "jump",
			"[o]" .. nbsp .. "jump+close",
			"[t]" .. nbsp .. "filter",
			"[r]" .. nbsp .. "refresh",
			"[q]" .. nbsp .. "close",
		}, "  "),
		string.rep("─", 42),
	}
	local line_map = {}
	local highlights = {}

	if #visible == 0 then
		table.insert(out, "  (no headings or TODOs found)")
	else
		for _, item in ipairs(visible) do
			local row = #out + 1
			if item.kind == "heading" then
				local indent = string.rep("  ", math.max(0, item.level - 1))
				local display = indent .. item.text
				table.insert(out, display)
				table.insert(highlights, { row - 1, 0, -1, item.level == 1 and "Title" or "Function" })
			else
				local prefix = string.format("  %d·[%s] ", item.n, item.tag)
				local display = prefix .. item.text
				table.insert(out, display)
				local hl = TAG_HL[item.tag] or "DiagnosticError"
				table.insert(highlights, { row - 1, 2, #prefix, hl })
			end
			line_map[row] = item
		end
	end

	vim.bo[toc_buf].modifiable = true
	vim.api.nvim_buf_set_lines(toc_buf, 0, -1, false, out)
	vim.bo[toc_buf].modifiable = false

	vim.api.nvim_buf_clear_namespace(toc_buf, NS, 0, -1)
	vim.api.nvim_buf_add_highlight(toc_buf, NS, "Title", 0, 0, -1)
	vim.api.nvim_buf_add_highlight(toc_buf, NS, "Comment", 1, 0, -1)
	vim.api.nvim_buf_add_highlight(toc_buf, NS, "Comment", 2, 0, -1)
	for _, h in ipairs(highlights) do
		vim.api.nvim_buf_add_highlight(toc_buf, NS, h[4], h[1], h[2], h[3])
	end

	vim.b[toc_buf].typst_toc_map = line_map
	vim.b[toc_buf].typst_toc_todos_only = todos_only
end

function M.toggle(src_buf)
	src_buf = src_buf or vim.api.nvim_get_current_buf()
	local existing_win = find_toc_win()
	if existing_win then
		vim.api.nvim_win_close(existing_win, true)
		return
	end

	local src_win = vim.api.nvim_get_current_win()
	local toc_buf = vim.api.nvim_create_buf(false, true)
	vim.b[toc_buf].typst_toc_window = true
	vim.b[toc_buf].typst_toc_src_buf = src_buf
	vim.b[toc_buf].typst_toc_src_win = src_win

	vim.bo[toc_buf].buftype = "nofile"
	vim.bo[toc_buf].bufhidden = "wipe"
	vim.bo[toc_buf].swapfile = false
	vim.bo[toc_buf].filetype = "typst_toc"
	pcall(vim.api.nvim_buf_set_name, toc_buf, TOC_BUF_NAME)

	vim.cmd("topleft vertical 46split")
	local toc_win = vim.api.nvim_get_current_win()
	vim.api.nvim_win_set_buf(toc_win, toc_buf)
	vim.wo[toc_win].number = false
	vim.wo[toc_win].relativenumber = false
	vim.wo[toc_win].signcolumn = "no"
	vim.wo[toc_win].spell = false
	vim.wo[toc_win].wrap = true
	vim.wo[toc_win].linebreak = true
	vim.wo[toc_win].breakindent = true
	vim.wo[toc_win].cursorline = true
	vim.wo[toc_win].winfixwidth = true

	render_toc(toc_buf, src_buf, false)
	vim.api.nvim_win_set_cursor(toc_win, { math.min(4, vim.api.nvim_buf_line_count(toc_buf)), 0 })

	local function jump(close_after)
		local row = vim.api.nvim_win_get_cursor(toc_win)[1]
		local item = (vim.b[toc_buf].typst_toc_map or {})[row]
		if not item then
			return
		end
		if vim.api.nvim_win_is_valid(src_win) then
			vim.api.nvim_set_current_win(src_win)
			if vim.api.nvim_win_get_buf(src_win) ~= src_buf and vim.api.nvim_buf_is_valid(src_buf) then
				vim.api.nvim_win_set_buf(src_win, src_buf)
			end
			vim.api.nvim_win_set_cursor(src_win, { item.lnum, item.col })
			vim.cmd("normal! zz")
		end
		if close_after and vim.api.nvim_win_is_valid(toc_win) then
			vim.api.nvim_win_close(toc_win, true)
		end
	end

	local opts = { buffer = toc_buf, silent = true, nowait = true }
	vim.keymap.set("n", "<CR>", function() jump(false) end, opts)
	vim.keymap.set("n", "o", function() jump(true) end, opts)
	vim.keymap.set("n", "q", function()
		if vim.api.nvim_win_is_valid(toc_win) then
			vim.api.nvim_win_close(toc_win, true)
		end
	end, opts)
	vim.keymap.set("n", "<Esc>", function()
		if vim.api.nvim_win_is_valid(toc_win) then
			vim.api.nvim_win_close(toc_win, true)
		end
	end, opts)
	vim.keymap.set("n", "r", function()
		if vim.api.nvim_buf_is_valid(src_buf) then
			render_toc(toc_buf, src_buf, vim.b[toc_buf].typst_toc_todos_only)
		end
	end, opts)
	vim.keymap.set("n", "t", function()
		if vim.api.nvim_buf_is_valid(src_buf) then
			render_toc(toc_buf, src_buf, not vim.b[toc_buf].typst_toc_todos_only)
		end
	end, opts)
end

M._parse_buffer = parse_buffer

return M
