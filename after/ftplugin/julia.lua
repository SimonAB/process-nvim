-- Configuration for Julia documentation
-- Keep K on the LSP path while the server initialises, avoiding shell-based keyword lookup.

vim.keymap.set("n", "K", function()
	local bufnr = vim.api.nvim_get_current_buf()
	if not vim.api.nvim_buf_is_valid(bufnr) then
		return
	end
	for _, client in ipairs(vim.lsp.get_clients({ name = "julials", bufnr = bufnr })) do
		if client.initialized and client:supports_method("textDocument/hover") then
			vim.lsp.buf.hover()
			return
		end
	end
	vim.notify("Julia documentation is waiting for the language server.", vim.log.levels.INFO)
end, { buffer = true, desc = "Show Julia documentation" })
