-- Integration check: queued diagnostics still cover unopened files and clear after edits.
-- Run with the normal configuration: nvim --headless -n -i NONE -l this-file
local root = vim.fn.tempname()
local client
local reports = {}
local original_start = vim.lsp.start
vim.lsp.start = function(config, ...)
	if config.name == "julials" then
		-- Exercise push publishing explicitly; the normal client may negotiate pull mode.
		config.capabilities.workspace.diagnostics.refreshSupport = false
	end
	return original_start(config, ...)
end
local function check()
	vim.fn.mkdir(root, 'p')
	vim.fn.writefile({ 'using LinearAlgebra' }, root .. '/open.jl')
	vim.fn.writefile({ 'broken =' }, root .. '/closed.jl')
	vim.cmd.edit(root .. '/open.jl')
	assert(vim.wait(60000, function()
		client = vim.lsp.get_clients({ name = 'julials', bufnr = 0 })[1]
		return client and client.initialized
	end, 50), 'Julia failed to initialise')
	local default_handler = vim.lsp.handlers['textDocument/publishDiagnostics']
	client.handlers['textDocument/publishDiagnostics'] = function(err, result, ctx, config)
		reports[vim.uv.fs_realpath(vim.uri_to_fname(result.uri)) or vim.uri_to_fname(result.uri)] = result.diagnostics
		return default_handler(err, result, ctx, config)
	end
	local uri = vim.uv.fs_realpath(root .. '/closed.jl')
	assert(vim.wait(20000, function() return reports[uri] and #reports[uri] > 0 end, 50),
		'Queued sweep did not diagnose an unopened file: ' .. vim.inspect(reports))
	local response = client:request_sync('textDocument/hover', {
		textDocument = { uri = vim.uri_from_bufnr(0) },
		position = { line = 0, character = 1 },
	}, 30000, 0)
	assert(response and response.result and vim.inspect(response.result):find('using'),
		'Keyword hover failed')
	vim.cmd.edit(root .. '/closed.jl')
	vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'answer = 42' })
	vim.api.nvim_exec_autocmds("TextChanged", { buffer = 0 })
	assert(vim.wait(20000, function() return reports[uri] and #reports[uri] == 0 end, 50),
		'Diagnostics did not clear after an edit')
	print('Responsive Julia LSP: keyword hover, unopened-file diagnostics and edit clearing passed')
end
local ok, err = xpcall(check, debug.traceback)
for _, item in ipairs(vim.lsp.get_clients({ name = 'julials' })) do item:stop(true) end
vim.wait(3000, function() return #vim.lsp.get_clients({ name = 'julials' }) == 0 end, 50)
vim.fn.delete(root, 'rf')
if not ok then
	vim.api.nvim_err_writeln(err)
	vim.cmd('cquit 1')
else
	vim.cmd('qa!')
end
