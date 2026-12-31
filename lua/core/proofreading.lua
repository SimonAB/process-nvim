-- =============================================================================
-- PROOFREADING
-- PURPOSE: Navigate native spelling and Harper hints in writing buffers.
-- =============================================================================

local Proofreading = {}

---Use native spelling so Treesitter exclusions and personal dictionaries still apply.
---Compare positions in byte order, counting a wrapped target after any direct hit.
---@param forward boolean
local function move_proofreading(forward)
	local bufnr = vim.api.nvim_get_current_buf()
	local win = vim.api.nvim_get_current_win()
	if not vim.api.nvim_buf_is_valid(bufnr) or not vim.api.nvim_win_is_valid(win) then
		return
	end

	local motion = forward and "]s" or "[s"
	local hints = vim.tbl_filter(function(item)
		return item.source == "Harper"
	end, vim.diagnostic.get(bufnr))
	if #hints == 0 then
		pcall(vim.cmd, "normal! " .. vim.v.count1 .. motion)
		return
	end

	local direction = forward and 1 or -1
	local line_count = vim.api.nvim_buf_line_count(bufnr)
	for _ = 1, vim.v.count1 do
		local view = vim.fn.winsaveview()
		local best, best_row, best_col

		---Rank spelling and grammar together, skipping the current position.
		---@param row integer One-based line
		---@param col integer Zero-based byte column
		local function consider(row, col)
			local rows = direction * (row - view.lnum)
			local cols = direction * (col - view.col)
			if rows == 0 and cols == 0 then
				return
			end
			if rows < 0 or (rows == 0 and cols < 0) then
				if not vim.o.wrapscan then
					return
				end
				rows = rows + line_count
			end
			if not best or rows < best_row or (rows == best_row and cols < best_col) then
				best, best_row, best_col = { row, col }, rows, cols
			end
		end

		if vim.wo[win].spell then
			pcall(vim.cmd, "silent! keepjumps normal! " .. motion)
			local cursor = vim.api.nvim_win_get_cursor(win)
			consider(cursor[1], cursor[2])
			vim.fn.winrestview(view)
		end
		for _, hint in ipairs(hints) do
			consider(hint.lnum + 1, hint.col)
		end
		if not best then
			break
		end
		vim.api.nvim_win_set_cursor(win, best)
	end
end

---Offer Harper fixes only inside a hint. Return the original keys elsewhere so
---Neovim retains its spelling menu, counts and spelling language.
---@param client vim.lsp.Client
---@param bufnr integer
---@return string
local function suggest_correction(client, bufnr)
	if not vim.api.nvim_buf_is_valid(bufnr) or client:is_stopped() then
		return "z="
	end
	local row, col = vim.fn.line(".") - 1, vim.fn.col(".") - 1
	for _, hint in ipairs(vim.diagnostic.get(bufnr)) do
		if hint.source == "Harper"
			and (row > hint.lnum or (row == hint.lnum and col >= hint.col))
			and (row < hint.end_lnum or (row == hint.end_lnum and col < hint.end_col))
		then
			vim.lsp.buf.code_action({
				filter = function(_, client_id)
					return client_id == client.id
				end,
			})
			return ""
		end
	end
	return "z="
end

---Add proofreading motions while Harper is attached to this document.
---@param client vim.lsp.Client
---@param bufnr integer
function Proofreading.attach(client, bufnr)
	if not vim.api.nvim_buf_is_valid(bufnr) then
		return
	end
	local map = vim.keymap.set
	map("n", "z=", function()
		return suggest_correction(client, bufnr)
	end, { buffer = bufnr, expr = true, desc = "Suggest grammar or spelling corrections" })
	map("n", "]s", function()
		move_proofreading(true)
	end, { buffer = bufnr, desc = "Next spelling or Harper issue" })
	map("n", "[s", function()
		move_proofreading(false)
	end, { buffer = bufnr, desc = "Previous spelling or Harper issue" })

	vim.api.nvim_create_autocmd("LspDetach", {
		group = vim.api.nvim_create_augroup("HarperProofreading", { clear = false }),
		buffer = bufnr,
		desc = "Restore native spelling motions when Harper detaches",
		callback = function(args)
			if args.data.client_id == client.id and vim.api.nvim_buf_is_valid(args.buf) then
				for _, key in ipairs({ "]s", "[s", "z=" }) do
					pcall(vim.keymap.del, "n", key, { buffer = args.buf })
				end
				return true
			end
		end,
	})
end

return Proofreading
