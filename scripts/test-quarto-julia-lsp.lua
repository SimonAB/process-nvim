-- Quarto Julia chunk LSP via otter.nvim (julials on otter buffer; hover/completion from qmd).
-- Run from the Neovim config root with the normal config:
--   nvim --headless -n -i NONE -c 'luafile scripts/test-quarto-julia-lsp.lua'

local root = vim.fn.tempname()
vim.fn.mkdir(root .. "/julia", "p")
vim.fn.writefile({ "[deps]" }, root .. "/julia/Project.toml")
local qmd = root .. "/demo.qmd"
vim.fn.writefile({
	"---",
	'title: "demo"',
	"engine: julia",
	"---",
	"",
	"```{julia}",
	"sin(1.0)",
	"```",
	"",
}, qmd)

local function fail(msg)
	vim.api.nvim_err_writeln(msg)
	vim.fn.delete(root, "rf")
	vim.cmd("cquit 1")
end

vim.cmd.edit(vim.fn.fnameescape(qmd))
vim.wait(3000)

local main = vim.api.nvim_get_current_buf()
local raft = require("otter.keeper").rafts[main]
if not raft or not raft.buffers or not raft.buffers.julia then
	fail("otter did not create a julia buffer (is the julia treesitter parser installed?)")
end

local jbuf = raft.buffers.julia
local ready = vim.wait(60000, function()
	local client = vim.lsp.get_clients({ name = "julials", bufnr = jbuf })[1]
	return client and client.initialized
end, 50)
if not ready then
	fail("julials did not initialise on the otter julia buffer")
end

local client = vim.lsp.get_clients({ name = "julials", bufnr = jbuf })[1]
local expect_root = vim.fn.resolve(root .. "/julia")
if vim.fn.resolve(client.config.root_dir) ~= expect_root then
	fail("expected root " .. expect_root .. ", got " .. tostring(client.config.root_dir))
end

local line, col
for i, text in ipairs(vim.api.nvim_buf_get_lines(jbuf, 0, -1, false)) do
	local found = text:find("sin", 1, true)
	if found then
		line, col = i - 1, found - 1
		break
	end
end
if not line then
	fail("sin(1.0) missing from otter julia buffer")
end

-- Allow LanguageServer a short settle after initialisation.
vim.wait(5000)
vim.api.nvim_win_set_cursor(0, { line + 1, col })

local direct = client:request_sync("textDocument/hover", {
	textDocument = { uri = vim.uri_from_bufnr(jbuf) },
	position = { line = line, character = col },
}, 60000, jbuf)
if not (direct and direct.result and vim.inspect(direct.result):lower():find("sine", 1, true)) then
	fail("direct julials hover failed: " .. vim.inspect(direct))
end

local from_main = vim.lsp.buf_request_sync(main, "textDocument/hover", {
	textDocument = { uri = vim.uri_from_bufnr(main) },
	position = { line = line, character = col },
}, 60000)
local otter_hover_ok = false
if from_main then
	for _, res in pairs(from_main) do
		if res.result and vim.inspect(res.result):lower():find("sine", 1, true) then
			otter_hover_ok = true
			break
		end
	end
end
if not otter_hover_ok then
	fail("hover from qmd via otter-ls failed: " .. vim.inspect(from_main))
end

print("Quarto Julia LSP via otter: attach, project root, direct and proxied hover passed")
for _, item in ipairs(vim.lsp.get_clients({ name = "julials" })) do
	item:stop(true)
end
vim.wait(3000, function()
	return #vim.lsp.get_clients({ name = "julials" }) == 0
end, 50)
vim.fn.delete(root, "rf")
vim.cmd("qa!")
