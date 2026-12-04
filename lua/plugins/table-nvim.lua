-- Configuration for table-nvim
-- Automatic table formatting and alignment for Markdown tables.
-- The plugin attaches on FileType for each listed filetype, including Quarto.

local ok, table_nvim = pcall(require, "table-nvim")
if not ok then
	vim.notify("table-nvim not found", vim.log.levels.WARN)
	return
end

-- A previous config registered this group for *.qmd and called utils.get_tbl_root.
-- Clearing it covers a config reload; a fresh start never creates the group.
pcall(vim.api.nvim_del_augroup_by_name, "table-nvim-extended")

-- Quarto documents contain Markdown tables. Listing the filetype lets the
-- plugin format them on InsertLeave. A separate callback used to call
-- utils.get_tbl_root, which this plugin no longer exports.
table_nvim.setup({
	-- Insert a space around column separators (e.g., "| col |" instead of "|col|")
	padd_column_separators = true,
	filetypes = { "markdown", "mdx", "quarto" },
})

-- Custom key mappings under <leader>Kt for table operations.
-- These sit alongside the plugin's default Alt-key mappings.
local ok_edit, edit = pcall(require, "table-nvim.edit")
local ok_nav, nav = pcall(require, "table-nvim.nav")

if ok_edit and ok_nav then
	local api = vim.api

	local keymap_group = api.nvim_create_augroup("TableNvimKeymaps", { clear = true })

	-- Register which-key group for table operations
	local ok_wk, wk = pcall(require, "which-key")
	if ok_wk then
		wk.add({
			{ "<leader>Kt", group = "Table" },
		})
	end

	-- Helper function to set up key mappings
	local function setup_table_keymaps(bufnr)
		-- Format/realign table
		vim.keymap.set("n", "<leader>Ktf", function()
			table_nvim.render()
		end, { buffer = bufnr, desc = "Format table" })

		-- Navigation. move() now takes a direction object; use the wrappers.
		vim.keymap.set("n", "<leader>Ktn", function()
			nav.move_next()
		end, { buffer = bufnr, desc = "Next cell" })

		vim.keymap.set("n", "<leader>Ktp", function()
			nav.move_prev()
		end, { buffer = bufnr, desc = "Previous cell" })

		-- Row operations
		vim.keymap.set("n", "<leader>Kto", function()
			edit.insert_row_down()
		end, { buffer = bufnr, desc = "Insert row below" })

		vim.keymap.set("n", "<leader>KtO", function()
			edit.insert_row_up()
		end, { buffer = bufnr, desc = "Insert row above" })

		vim.keymap.set("n", "<leader>KtJ", function()
			edit.move_row_down()
		end, { buffer = bufnr, desc = "Move row down" })

		vim.keymap.set("n", "<leader>KtK", function()
			edit.move_row_up()
		end, { buffer = bufnr, desc = "Move row up" })

		-- Column operations
		vim.keymap.set("n", "<leader>Kti", function()
			edit.insert_column_right()
		end, { buffer = bufnr, desc = "Insert column right" })

		vim.keymap.set("n", "<leader>KtI", function()
			edit.insert_column_left()
		end, { buffer = bufnr, desc = "Insert column left" })

		vim.keymap.set("n", "<leader>KtL", function()
			edit.move_column_right()
		end, { buffer = bufnr, desc = "Move column right" })

		vim.keymap.set("n", "<leader>KtH", function()
			edit.move_column_left()
		end, { buffer = bufnr, desc = "Move column left" })

		vim.keymap.set("n", "<leader>Ktdc", function()
			edit.delete_current_column()
		end, { buffer = bufnr, desc = "Delete column" })

		-- Table creation
		vim.keymap.set("n", "<leader>Ktt", function()
			edit.insert_table()
		end, { buffer = bufnr, desc = "Insert table" })

		vim.keymap.set("n", "<leader>KtT", function()
			edit.insert_table_alt()
		end, { buffer = bufnr, desc = "Insert table (no outline)" })
	end

	-- Set up key mappings for markdown and quarto filetypes
	api.nvim_create_autocmd("FileType", {
		group = keymap_group,
		pattern = { "markdown", "pandoc", "text", "quarto" },
		callback = function()
			setup_table_keymaps(api.nvim_get_current_buf())
		end,
		desc = "Table-nvim: Set up <leader>Kt keymaps",
	})

	-- Also set up keymaps for file patterns (in case filetype isn't set correctly)
	api.nvim_create_autocmd("BufEnter", {
		group = keymap_group,
		pattern = { "*.md", "*.mdx", "*.qmd", "*.pandoc", "*.txt" },
		callback = function(opts)
			-- Only set up if filetype matches or is markdown-like
			local ft = vim.bo[opts.buf].filetype
			if ft == "" or ft == "markdown" or ft == "pandoc" or ft == "text" or ft == "quarto" then
				setup_table_keymaps(opts.buf)
			end
		end,
		desc = "Table-nvim: Set up <leader>Kt keymaps for markdown files",
	})
end
