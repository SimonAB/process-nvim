-- Julia LSP integration check using the normal Neovim configuration.
-- Run: nvim --headless -n -i NONE -c 'luafile scripts/test-julia-lsp.lua'

local clients = {}
local test_dir = vim.fn.tempname() .. [[ Julia's $project]]
local function check()
	local started_at = vim.uv.hrtime()
	vim.fn.mkdir(test_dir, 'p')
	vim.fn.writefile({ 'sin(1.0)' }, test_dir .. '/smoke.jl')
	vim.cmd.edit(vim.fn.fnameescape(test_dir .. '/smoke.jl'))
	local ready = vim.wait(60000, function()
		clients = vim.lsp.get_clients({ name = 'julials', bufnr = 0 })
		return clients[1] and clients[1].initialized
	end, 100)
	local ready_seconds = (vim.uv.hrtime() - started_at) / 1e9
	assert(ready, 'Julia LSP did not initialise; inspect :LspLog')
	assert(#clients == 1, 'Expected exactly one Julia client')
	local client = clients[1]
	local resolve = client.capabilities.textDocument.completion.completionItem.resolveSupport
	assert(resolve and vim.tbl_contains(resolve.properties, "documentation"),
		'Completion must support resolving documentation')
	assert(vim.uv.fs_realpath(client.config.cmd[#client.config.cmd]) == vim.uv.fs_realpath(test_dir),
		'Incorrect project argument: ' .. vim.inspect(client.config.cmd))
	assert(client.config.cmd[#client.config.cmd - 1]:find('LanguageServer.runserver()', 1, true),
		'Use the documented LanguageServer entry point')
	local response = client:request_sync('textDocument/hover', {
		textDocument = { uri = vim.uri_from_bufnr(0) },
		position = { line = 0, character = 1 },
	}, 30000, 0)
	assert(response and not response.err and response.result,
		'Julia hover failed or timed out')
	local contents = response.result.contents
	assert(contents and vim.inspect(contents):lower():find('sine', 1, true),
		'Expected sin documentation')

	-- Exercise the typing paths separately: hover training does not cover these handlers.
	vim.api.nvim_buf_set_lines(0, -1, -1, false, { 'prin' })
	vim.api.nvim_exec_autocmds('TextChanged', { buffer = 0 })
	local completion = vim.lsp.buf_request_sync(0, 'textDocument/completion', {
		textDocument = { uri = vim.uri_from_bufnr(0) },
		position = { line = 1, character = 4 },
	}, 30000)[client.id]
	assert(completion and completion.result, 'Completion failed')
	local has_println = false
	for _, item in ipairs(completion.result.items or completion.result) do
		if item.label:find('println', 1, true) then has_println = true end
	end
	assert(has_println, 'Expected println completion')
	vim.api.nvim_buf_set_lines(0, 1, 2, false, { 'println(' })
	vim.api.nvim_exec_autocmds('TextChanged', { buffer = 0 })
	local signature = vim.lsp.buf_request_sync(0, 'textDocument/signatureHelp', {
		textDocument = { uri = vim.uri_from_bufnr(0) },
		position = { line = 1, character = 8 },
	}, 30000)[client.id]
	assert(signature and signature.result and #signature.result.signatures > 0,
		'Expected println signatures')
	print(string.format('Julia LSP passed (hover, completion, signature): ready %.2fs, total %.2fs',
		ready_seconds, (vim.uv.hrtime() - started_at) / 1e9))
end

local ok, err = xpcall(check, debug.traceback)
for _, client in ipairs(vim.lsp.get_clients({ name = 'julials' })) do
	client:stop(true)
end
-- Let Neovim release workspace watchers before removing their directory.
vim.wait(3000, function()
	return #vim.lsp.get_clients({ name = 'julials' }) == 0
end, 50)
vim.fn.delete(test_dir, 'rf')
if not ok then
	vim.api.nvim_err_writeln(err)
	os.exit(1)
else
	vim.cmd('qa!')
end
