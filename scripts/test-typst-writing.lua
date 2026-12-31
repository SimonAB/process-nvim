-- Exercise the installed language servers in a disposable Typst project.
-- Run with the normal configuration as described in scripts/README.md.

---Check the active buffer for a diagnostic from a particular source.
---@param source string
---@param code? string
---@return boolean
local function has_diagnostic(source, code)
	for _, item in ipairs(vim.diagnostic.get(0)) do
		if item.source == source and (not code or item.code == code) then
			return true
		end
	end
	return false
end

---Check the actual save and format paths, including a semantic token refresh after saving.
local function check_writing()
	local root = vim.fn.tempname()
	vim.fn.mkdir(root .. "/.git", "p")
	local file = root .. "/main.typ"
	local lines = {
		"#let example() = {",
		"  [First paragraph]",
		"  return [Second paragraph]",
		"}",
		"#example()",
		"#let sample=(1,2,3)",
		"",
		"It is a interesting result.",
		"We could of measured the effect.",
		"",
		"The colour is bluuue.",
		"",
		"Les résultats montrent une différence significative entre les groupes.",
	}
	vim.fn.writefile(lines, file)
	vim.cmd.edit(vim.fn.fnameescape(file))
	local bufnr = vim.api.nvim_get_current_buf()
	assert(vim.wait(12000, function()
		return has_diagnostic("typst") and has_diagnostic("Harper", "AnA")
	end), "Expected both Tinymist and Harper. Check :LspInfo and :Mason")
	assert(not vim.tbl_contains(vim.lsp.config.harper_ls.filetypes, "lua"))
	assert(vim.wo.spell and vim.bo.spelllang == "en_gb")
	assert(vim.fn.spellbadword("bluuue")[1] == "bluuue")
	assert(not has_diagnostic("Harper", "SpellCheck"), "Duplicate spelling diagnostics")
	assert(has_diagnostic("Harper", "ModalOf"), "Missing grammar hint")
	for _, item in ipairs(vim.diagnostic.get(bufnr)) do
		assert(item.source ~= "Harper" or item.lnum ~= 12, "Harper flagged the French sample")
	end

	assert(not has_diagnostic("tinymist-lint"), "Lint should wait for a save")
	vim.cmd("silent write")
	assert(vim.wait(5000, function()
		return has_diagnostic("tinymist-lint")
	end), "Missing on-save lint warning")
	vim.wait(800)
	assert(has_diagnostic("tinymist-lint"), "Lint warning disappeared after saving")
	assert(vim.fn.getline(6) == lines[6], "Save formatted the document")

	-- A compiler warning between the grammar hints and typo must not become a stop.
	local ns = vim.api.nvim_create_namespace("TypstProofreadingTest")
	vim.diagnostic.set(ns, bufnr, {
		{ lnum = 9, col = 0, source = "typst", message = "Unrelated compiler warning" },
	})
	vim.api.nvim_win_set_cursor(0, { 7, 0 })
	for _, step in ipairs({ { "]s", 8 }, { "]s", 9 }, { "]s", 11 }, { "[s", 9 }, { "[s", 8 },
		{ "2]s", 11 } }) do
		vim.api.nvim_feedkeys(step[1], "mx", false)
		assert(vim.fn.line(".") == step[2], step[1] .. " landed on " .. vim.fn.line("."))
	end
	vim.diagnostic.reset(ns, bufnr)

	-- Intercept the picker, leaving the real Harper requests and edits in place.
	local select = vim.ui.select
	local choices
	vim.ui.select = function(items, opts, choose)
		choices = vim.tbl_map(opts.format_item, items)
		choose(items[1], 1)
	end
	vim.api.nvim_win_set_cursor(0, { 8, 6 })
	vim.api.nvim_feedkeys("z=", "mx", false)
	local corrected = vim.wait(4000, function()
		return vim.fn.getline(8) == "It is an interesting result."
	end)
	vim.ui.select = select
	assert(corrected, "Harper correction failed: " .. vim.inspect(choices))
	vim.api.nvim_buf_set_lines(bufnr, 7, 8, false, { lines[8] })
	vim.api.nvim_win_set_cursor(0, { 11, 14 })
	vim.api.nvim_feedkeys("1z=", "mx", false)
	assert(vim.fn.getline(11) ~= lines[11], "Native spelling correction failed")
	vim.api.nvim_buf_set_lines(bufnr, 10, 11, false, { lines[11] })

	vim.api.nvim_feedkeys(vim.keycode(vim.g.mapleader .. "Lf"), "mx", false)
	assert(vim.wait(5000, function()
		return vim.fn.getline(6) == "#let sample = (1, 2, 3)"
	end), "Formatting shortcut failed")
	assert(vim.fn.getline(8) == lines[8] and vim.fn.getline(9) == lines[9], "Prose reflowed")
	assert(vim.fn.exists(":LspTinymistPinMain") == 2, "Lost Tinymist project commands")

	-- Both files share one server. Changing buffers should change its active document.
	local other = root .. "/other.typ"
	vim.fn.writefile({ "#unknownname" }, other)
	vim.cmd.edit(vim.fn.fnameescape(other))
	assert(vim.wait(5000, function()
		return has_diagnostic("typst")
	end), "Missing diagnostics in the second document")
	vim.cmd.buffer(bufnr)
	vim.cmd("silent write")
	assert(vim.wait(5000, function()
		return has_diagnostic("tinymist-lint")
	end), "Missing lint after returning to the first document")
	print("Typst lint, formatting, Harper and native spell checks passed")
end

-- Let Neovim enter the main loop before waiting for the deferred LSP setup.
vim.schedule(function()
	local ok, err = xpcall(check_writing, debug.traceback)
	if not ok then
		vim.api.nvim_err_writeln(err)
		vim.cmd("cquit 1")
	end
	vim.cmd("qa!")
end)
