-- Configuration for quarto-nvim
-- Quarto document authoring support with multi-language LSP via otter.nvim.
-- Interactive chunk execution uses the Julia REPL send mappings (<C-c>), not Molten.
-- Julia chunk LSP needs the julia treesitter parser (see lua/plugins/nvim-treesitter.lua).

local ok, quarto = pcall(require, "quarto")
if ok then
	quarto.setup({
		debug = false,
		closePreviewOnExit = true,
		lspFeatures = {
			enabled = true,
			-- Match ```{julia} / ```{r} fences (not plain ```julia).
			chunks = "curly",
			languages = { "r", "python", "julia", "bash", "html" },
			diagnostics = {
				enabled = true,
				triggers = { "BufWritePost" },
			},
			completion = {
				enabled = true,
			},
		},
		-- Prefer the ToggleTerm Julia REPL (<C-c> / <C-i>) for chunks and selected lines.
		codeRunner = {
			enabled = false,
			default_method = nil,
			ft_runners = {},
			never_run = { "yaml" },
		},
	})
end
