-- =============================================================================
-- JULIA LSP SYSIMAGE
-- PURPOSE: Use a local sysimage only while Julia and the server manifest still match.
-- =============================================================================

local JuliaLspSysimage = {}
local cached_path
local has_checked = false

---Forget a previous selection so the next lookup re-reads metadata.
function JuliaLspSysimage.reset_cache()
	cached_path = nil
	has_checked = false
end

---Absolute path of the optional LanguageServer sysimage in Neovim's cache.
---@return string
function JuliaLspSysimage.image_path()
	return vim.fn.stdpath("cache") .. "/julia-lsp/LanguageServer.so"
end

---SHA-256 of a file's raw bytes (matches Julia `sha256(read(path))`).
---@param path string
---@return string|nil
local function file_sha256(path)
	local fd = vim.uv.fs_open(path, "r", 438)
	if not fd then
		return nil
	end
	local stat = vim.uv.fs_fstat(fd)
	if not stat then
		vim.uv.fs_close(fd)
		return nil
	end
	local data = vim.uv.fs_read(fd, stat.size, 0)
	vim.uv.fs_close(fd)
	if type(data) ~= "string" then
		return nil
	end
	return vim.fn.sha256(data)
end

---Return a compatible local sysimage, falling back quietly after updates.
---@return string|nil
function JuliaLspSysimage.get_path()
	if has_checked then
		return cached_path
	end
	has_checked = true
	local path = JuliaLspSysimage.image_path()
	local project = vim.fn.expand("~/.julia/environments/nvim-lspconfig/Manifest.toml")
	if vim.fn.filereadable(path) ~= 1 or vim.fn.filereadable(project) ~= 1 then
		return nil
	end
	local ok, metadata = pcall(vim.fn.readfile, path .. ".meta")
	if not ok or #metadata < 2 then
		return nil
	end
	if metadata[3] then
		if vim.g.julia_lsp_responsive == false then
			return nil
		end
		local shim = vim.fn.stdpath("config") .. "/scripts/julia-lsp-responsive.jl"
		local shim_hash = file_sha256(shim)
		if not shim_hash or shim_hash ~= metadata[3] then
			return nil
		end
	end
	local has_version, result = pcall(function()
		return vim.system({ "julia", "--version" }, { text = true }):wait(3000)
	end)
	if not has_version or result.code ~= 0 or not result.stdout then
		return nil
	end
	local version = result.stdout:match("julia version ([^%s]+)")
	local manifest_hash = file_sha256(project)
	if version == metadata[1] and manifest_hash and manifest_hash == metadata[2] then
		cached_path = path
	end
	return cached_path
end

return JuliaLspSysimage
