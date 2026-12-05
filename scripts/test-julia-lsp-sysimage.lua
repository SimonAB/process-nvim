-- Check sysimage compatibility gates without starting Julia or loading an image.
-- Run from the Neovim config root:
--   nvim --headless -u NONE -i NONE -l scripts/test-julia-lsp-sysimage.lua
local root = vim.fn.tempname()
vim.fn.mkdir(root .. '/julia-lsp', 'p')
local image = root .. '/julia-lsp/LanguageServer.so'
local manifest = root .. '/Manifest.toml'
vim.fn.writefile({ 'manifest fixture' }, manifest)

---@param path string
---@return string
local function file_sha256(path)
	local fd = assert(vim.uv.fs_open(path, 'r', 438))
	local stat = assert(vim.uv.fs_fstat(fd))
	local data = assert(vim.uv.fs_read(fd, stat.size, 0))
	vim.uv.fs_close(fd)
	return vim.fn.sha256(data)
end

local digest = file_sha256(manifest)
local original_stdpath, original_expand, original_system = vim.fn.stdpath, vim.fn.expand, vim.system
vim.fn.stdpath = function() return root end
vim.fn.expand = function() return manifest end
vim.system = function()
	return { wait = function() return { code = 0, stdout = 'julia version 1.13.4\n' } end }
end
local function get_module()
	package.loaded['core.julia-lsp-sysimage'] = nil
	return dofile('lua/core/julia-lsp-sysimage.lua')
end
local function get_path()
	return get_module().get_path()
end
local ok, err = pcall(function()
	assert(get_path() == nil, 'Missing image must fall back')
	vim.fn.writefile({}, image)
	assert(get_path() == nil, 'Missing metadata must fall back')
	vim.fn.writefile({ '1.13.4', digest }, image .. '.meta')
	assert(get_path() == image, 'Matching image should be selected')
	vim.fn.writefile({ '1.13.3', digest }, image .. '.meta')
	assert(get_path() == nil, 'Julia update must invalidate image')
	vim.fn.writefile({ '1.13.4', 'outdated manifest' }, image .. '.meta')
	assert(get_path() == nil, 'Package update must invalidate image')
	vim.fn.mkdir(root .. '/scripts', 'p')
	local shim = root .. '/scripts/julia-lsp-responsive.jl'
	vim.fn.writefile({ 'shim fixture' }, shim)
	local shim_hash = file_sha256(shim)
	vim.fn.writefile({ '1.13.4', digest, shim_hash }, image .. '.meta')
	assert(get_path() == image, 'Matching baked shim should be selected')
	vim.fn.writefile({ 'changed shim' }, shim)
	assert(get_path() == nil, 'Shim changes must invalidate image')
	vim.fn.writefile({ 'shim fixture' }, shim)
	vim.g.julia_lsp_responsive = false
	assert(get_path() == nil, 'Opt-out must reject an image with a baked shim')
	vim.g.julia_lsp_responsive = nil
	local module = get_module()
	assert(module.get_path() == image, 'Matching image should be selected again')
	module.reset_cache()
	vim.fn.writefile({ '1.13.3', digest, shim_hash }, image .. '.meta')
	assert(module.get_path() == nil, 'reset_cache must force revalidation')
end)
vim.fn.stdpath, vim.fn.expand, vim.system = original_stdpath, original_expand, original_system
vim.fn.delete(root, 'rf')
assert(ok, err)
print('Julia sysimage compatibility checks passed')
vim.cmd('qa!')
