-- Configuration for OmniWM
-- Load the active appearance from the shared palette module.

local ok, omniwm = pcall(require, "omniwm")
if not ok then
	vim.notify(tostring(omniwm), vim.log.levels.ERROR)
	return
end
omniwm.setup({ transparent = true })
