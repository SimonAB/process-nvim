-- Configuration for nvim-treesitter (main rewrite: install + queries; highlighting is Neovim core).
-- Old `require("nvim-treesitter.configs")` no longer exists — parsers must be installed via this API.

local ok, treesitter = pcall(require, "nvim-treesitter")
if not ok then
	return
end

treesitter.setup({
	-- Prefer stdpath('data')/site so parsers sit on runtimepath ahead of bundled ones when needed.
	install_dir = vim.fn.stdpath("data") .. "/site",
})

-- Languages used by editing, Quarto/otter chunks, and course materials.
-- Bundled Neovim parsers (lua/vim/markdown/…) are listed so :TSUpdate keeps them current.
local ensure_installed = {
	"bash",
	"bibtex",
	"comment",
	"css",
	"diff",
	"dockerfile",
	"html",
	"javascript",
	"json",
	"julia",
	"latex",
	"lua",
	"markdown",
	"markdown_inline",
	"python",
	"r",
	"regex",
	"scss",
	"toml",
	"typescript",
	"typst",
	"vim",
	"vimdoc",
	"yaml",
}

-- Async install is enough for interactive sessions; missing parsers are a no-op once present.
treesitter.install(ensure_installed)

-- Indent via treesitter when a parser is available for the buffer's language.
vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("NvimTreesitterIndent", { clear = true }),
	callback = function(args)
		local lang = vim.treesitter.language.get_lang(args.match)
		if not lang then
			return
		end
		local has_parser = pcall(vim.treesitter.language.add, lang)
		if has_parser then
			vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
		end
	end,
})
