-- Exercise the installed mappings without sending code to an interactive Julia session.
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.g.mapleader = " "
dofile("lua/keymaps-core.lua")
dofile("lua/keymaps-plugins.lua")

assert(vim.fn.maparg("<C-c>", "n", false, true).desc == "Send current code block to Julia REPL")
assert(vim.fn.maparg("<C-s>", "x") == "", "Remove the old selection sender")
assert(vim.fn.maparg("<C-s>", "n", false, true).desc == "Quick save")

local lines = { "x = [", "  1,", "  2", "]", "sum(x)" }
vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)

---Run the mapping in the editor so Visual mode and previous marks behave normally.
---@param keys string
local function press_keys(keys)
	vim.api.nvim_feedkeys(vim.keycode(keys), "mx", false)
end

local warning
vim.notify = function(message)
	warning = message
end
press_keys("gg<C-i>")
assert(warning and warning:find("No Julia terminal") and vim.fn.line(".") == 1)

-- Supply a terminal job for discovery and intercept its channel at the paste boundary.
local terminal = vim.api.nvim_create_buf(false, true)
local job = vim.api.nvim_buf_call(terminal, function()
	return vim.fn.jobstart({ "cat" }, { term = true })
end)
assert(job > 0)
local sent = {}
vim.api.nvim_chan_send = function(channel, payload)
	assert(channel == job)
	table.insert(sent, payload)
end

---Check full lines, one bracketed paste and the final cursor position.
---@param keys string
---@param first integer
---@param last integer
local function check_send(keys, first, last)
	sent = {}
	press_keys(keys .. "<C-i>")
	local expected = "\27[200~" .. table.concat(lines, "\n", first, last) .. "\n\27[201~"
	assert(vim.deep_equal(sent, { expected }), keys .. " sent " .. vim.inspect(sent))
	assert(vim.fn.mode() == "n", "Expected Normal mode after " .. keys)
	assert(vim.fn.line(".") == math.min(last + 1, #lines), "Wrong position after " .. keys)
end

check_send("gg", 1, 1)
check_send("ggV3j", 1, 4)
check_send("4GV2k", 2, 4)
check_send("2Gllvj", 2, 3)
check_send("gg<C-v>j", 1, 2)
check_send("4GVj", 4, 5)
check_send("G", 5, 5)

sent = {}
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "```{julia}", "x = 1", "x + 1", "```" })
press_keys("2G<C-c>")
assert(vim.deep_equal(sent, { "\27[200~x = 1\nx + 1\n\27[201~" }), "Send the chunk body")
vim.fn.jobstop(job)
print("Julia line and Visual send checks passed")
