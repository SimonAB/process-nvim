-- Benchmark Julia LSP startup and first hover in an isolated, dependency-free folder.
-- Run with nvim --headless -u NONE -i NONE -l scripts/benchmark-julia-lsp.lua
-- JULIA_LSP_IMAGE selects an experimental image; JULIA_LSP_TRACE captures compilation.

local root = vim.fn.tempname()
local client
local function benchmark()
	vim.fn.mkdir(root, 'p')
	vim.fn.writefile({ 'sin(1.0)' }, root .. '/probe.jl')
	vim.cmd.edit(root .. '/probe.jl')
	local command = { 'julia', '--project=@nvim-lspconfig', '--startup-file=no', '--history-file=no' }
	if vim.env.JULIA_LSP_IMAGE then
		table.insert(command, '--sysimage=' .. vim.env.JULIA_LSP_IMAGE)
	end
	if vim.env.JULIA_LSP_TRACE then
		table.insert(command, '--trace-compile=' .. vim.env.JULIA_LSP_TRACE)
	end
	vim.list_extend(command, { '-e', 'using LanguageServer; LanguageServer.runserver()', root })
	local started_at = vim.uv.hrtime()
	local id = vim.lsp.start({
		name = 'julials',
		cmd = command,
		root_dir = root,
		settings = { julia = { symbolCacheDownload = true } },
	})
	assert(id, 'Could not start Julia LSP')
	client = vim.lsp.get_client_by_id(id)
	assert(vim.wait(120000, function() return client.initialized end, 25),
		'Julia LSP initialisation timed out')
	local ready_seconds = (vim.uv.hrtime() - started_at) / 1e9
	local response = client:request_sync('textDocument/hover', {
		textDocument = { uri = vim.uri_from_bufnr(0) },
		position = { line = 0, character = 1 },
	}, 60000, 0)
	assert(response and not response.err and response.result
		and vim.inspect(response.result):lower():find('sine'), 'Expected sin documentation')
	print(string.format('ready=%.3fs documentation=%.3fs',
		ready_seconds, (vim.uv.hrtime() - started_at) / 1e9))
end

local ok, err = xpcall(benchmark, debug.traceback)
if client then
	client:stop(true)
	vim.wait(3000, function() return #vim.lsp.get_clients({ name = 'julials' }) == 0 end, 50)
end
vim.fn.delete(root, 'rf')
if not ok then
	vim.api.nvim_err_writeln(err)
	vim.cmd('cquit 1')
else
	vim.cmd('qa!')
end
