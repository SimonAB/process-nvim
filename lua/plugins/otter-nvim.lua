-- otter.nvim: multi-language LSP for Quarto / markdown fenced chunks.
-- Activation is driven by quarto-nvim's ftplugin when lspFeatures.enabled.

local ok, otter = pcall(require, "otter")
if not ok then
	return
end

otter.setup({
	lsp = {
		-- Match quarto-nvim diagnostics: refresh after write.
		diagnostic_update_events = { "BufWritePost" },
		-- Prefer a Julia/R project near the document over a distant .git root.
		root_dir = function(_, bufnr)
			local path = vim.api.nvim_buf_get_name(bufnr or 0)
			local start = path ~= "" and vim.fs.dirname(path) or vim.uv.cwd()
			return vim.fs.root(start, {
				"Project.toml",
				"JuliaProject.toml",
				"renv.lock",
				"DESCRIPTION",
				"_quarto.yml",
				".git",
			}) or vim.uv.cwd()
		end,
	},
	buffers = {
		set_filetype = true,
		write_to_disk = false,
		-- Quarto / Jupyter cell magics are not valid Julia.
		ignore_pattern = {
			python = "^(%s*[%%!].*)",
			julia = "^(%s*[%%!].*)",
		},
	},
	handle_leading_whitespace = true,
	verbose = {
		no_code_found = false,
	},
})
