-- Plugin Key Mappings
-- Purpose: All plugin-dependent mappings and helper functions (loaded after plugins)

-- This module intentionally contains everything that may require plugins.
-- Core, plugin-independent mappings live in `keymaps-core.lua`.
--
-- Maintenance notes:
-- - Prefer `pcall(require, ...)` for optional plugins to avoid hard startup failures.
-- - If a mapping can be expressed without plugins, put it in `keymaps-core.lua`.
-- - If you want even tighter lazy-loading, split this file further into per-plugin keymap
--   modules and load them in the same phase as their plugin.

local map = vim.keymap.set

-- ============================================================================
-- HELPER FUNCTIONS
-- ============================================================================

local function safe_cmd(cmd)
	return function()
		local success, err = pcall(vim.cmd, cmd)
		if not success then
			vim.notify("Command failed: " .. (err or "unknown error"), vim.log.levels.ERROR)
		end
	end
end

---Return the active Obsidian vault path if the client is configured.
---@return string|nil
local function get_obsidian_vault_path()
	local ok, obsidian = pcall(require, "obsidian")
	if not ok then
		return nil
	end
	local has_client, client = pcall(obsidian.get_client)
	if not has_client then
		return nil
	end
	return tostring(client:vault_root())
end

local function create_terminal(cmd, opts)
	local Terminal = require("toggleterm.terminal").Terminal
	local default_opts = {
		hidden = true,
		direction = "horizontal",
		close_on_exit = false,
		on_open = function(_)
			vim.cmd("startinsert!")
		end,
	}
	local terminal = Terminal:new(vim.tbl_extend("force", default_opts, opts or {}))
	terminal.cmd = cmd
	return terminal
end

---Return a best-effort Git root, falling back to the current working directory.
---@return string
local function get_project_root()
	local git_root = vim.fn.systemlist("git rev-parse --show-toplevel")[1]
	if not git_root or git_root == "" or git_root:match("fatal:") then
		return vim.loop.cwd() or vim.fn.getcwd()
	end
	return git_root
end

local function buffer_operation(bufferline_cmd, fallback_cmd)
	return function()
		local success = pcall(vim.cmd, bufferline_cmd)
		if not success then
			vim.cmd(fallback_cmd)
		end
	end
end

local function toggle_zen_mode()
	local ok, zen_mode = pcall(require, "zen-mode")
	if not ok then
		vim.notify("zen-mode.nvim not available", vim.log.levels.WARN)
		return
	end
	zen_mode.toggle()
end

---Safely call an obsidian.nvim util operation if available.
---@param operation_name string
---@return fun()
local function obsidian_operation(operation_name)
	return function()
		local ok, obsidian = pcall(require, "obsidian")
		if ok and obsidian.util and obsidian.util[operation_name] then
			obsidian.util[operation_name]()
			return
		end
		vim.notify("Obsidian operation '" .. operation_name .. "' not available", vim.log.levels.WARN)
	end
end

---Paste an image into the Obsidian vault and insert a link, then add two blank lines.
---Prefers obsidian.nvim's own paste command/utilities; falls back to platform clipboard tools.
local function paste_obsidian_image()
	local bufnr = vim.api.nvim_get_current_buf()
	if not vim.api.nvim_buf_is_valid(bufnr) or not vim.bo[bufnr].modifiable then
		return
	end
	local changedtick = vim.api.nvim_buf_get_changedtick(bufnr)
	local used_obsidian = false

	if vim.fn.exists(":ObsidianPasteImg") == 2 then
		local ok, err = pcall(vim.cmd, "ObsidianPasteImg")
		if not ok then
			vim.notify("Failed to paste image: " .. tostring(err), vim.log.levels.ERROR)
			return
		end
		used_obsidian = true
	else
		local ok, obsidian = pcall(require, "obsidian")
		if ok then
			if obsidian.util and type(obsidian.util) == "table" then
				if type(obsidian.util.paste_img_and_link) == "function" then
					pcall(obsidian.util.paste_img_and_link)
					used_obsidian = true
				elseif type(obsidian.util.paste_img) == "function" then
					pcall(obsidian.util.paste_img)
					used_obsidian = true
				end
			end
			if (not used_obsidian) and obsidian.commands and type(obsidian.commands) == "table" then
				if type(obsidian.commands.paste_img) == "function" then
					pcall(obsidian.commands.paste_img)
					used_obsidian = true
				end
			end
		end
	end

	if used_obsidian then
		-- Obsidian logs empty clipboards and cancelled pastes without raising an error.
		if not vim.api.nvim_buf_is_valid(bufnr)
			or vim.api.nvim_get_current_buf() ~= bufnr
			or vim.api.nvim_buf_get_changedtick(bufnr) == changedtick then
			return
		end
		vim.cmd("put =''")
		vim.cmd("put =''")
		return
	end

	local vault_path = get_obsidian_vault_path()
	if not vault_path then
		vim.notify("Obsidian vault path not available", vim.log.levels.ERROR)
		return
	end

	local attachments_dir = vault_path .. "/attachments"
	vim.fn.mkdir(attachments_dir, "p")

	local filename = os.date("%Y%m%d-%H%M%S") .. ".png"
	local fullpath = attachments_dir .. "/" .. filename

	local Platform = require("core.platform")
	local cmd = Platform.clipboard_image_paste_cmd(fullpath)
	if not cmd then
		vim.notify(
			"Failed to paste image: no platform clipboard image tool available (pngpaste / wl-paste / xclip)",
			vim.log.levels.ERROR
		)
		return
	end
	vim.fn.system(cmd)
	if vim.v.shell_error ~= 0 then
		vim.notify(
			"Failed to paste image: clipboard tool failed or clipboard is not an image",
			vim.log.levels.ERROR
		)
		return
	end

	local link_line = string.format("![%s](<../attachments/%s>)", filename, filename)
	vim.api.nvim_put({ link_line, "", "" }, "l", true, true)
end

---Safely call a quarto-nvim operation if available.
---@param operation_name string
---@return fun()
local function quarto_operation(operation_name)
	return function()
		local ok, quarto = pcall(require, "quarto")
		if ok and quarto[operation_name] then
			quarto[operation_name]()
			return
		end
		vim.notify("Quarto operation '" .. operation_name .. "' not available", vim.log.levels.WARN)
	end
end

---Find a Quarto project root by walking up for `_quarto.yml` / `_quarto.yaml`.
---@param start_dir string
---@return string|nil
local function find_quarto_project_root(start_dir)
	local dir = start_dir
	while dir and dir ~= "" do
		if vim.fn.filereadable(dir .. "/_quarto.yml") == 1
			or vim.fn.filereadable(dir .. "/_quarto.yaml") == 1
		then
			return dir
		end
		local parent = vim.fn.fnamemodify(dir, ":h")
		if parent == dir then
			break
		end
		dir = parent
	end
	return nil
end

---Append Quarto job output to a progress popup without hit-enter prompts.
---@param popup table|nil
---@param data string[]|nil
local function append_quarto_output(popup, data)
	if not popup or not data then
		return
	end
	for _, line in ipairs(data) do
		if line ~= "" then
			-- Strip ANSI colour codes from Quarto/pandoc output.
			local clean = line:gsub("\27%[[0-9;]*m", "")
			require("core.progress-popup").append_line(popup, clean)
		end
	end
end

---Start a Quarto render job with a progress popup (no Press-ENTER spam).
---@param cmd string[]
---@param opts table
---  title: string
---  cwd?: string
---  success_msg?: string
---  failure_msg?: string
local function start_quarto_render_job(cmd, opts)
	local ProgressPopup = require("core.progress-popup")
	local popup = ProgressPopup.create(opts.title or "Quarto render", {
		width = 88,
		height = 22,
	})
	ProgressPopup.set_lines(popup, {
		"",
		"  " .. table.concat(cmd, " "),
		"",
		"  Working…",
		"",
	})

	local job_opts = {
		cwd = opts.cwd,
		env = {
			TERM = "dumb",
			NO_COLOR = "1",
			NONINTERACTIVE = "1",
			CI = "1",
			PAGER = "cat",
			MANPAGER = "cat",
			GIT_PAGER = "cat",
			LESS = "FRX",
			MORE = "F",
		},
		on_stdout = function(_, data)
			vim.schedule(function()
				append_quarto_output(popup, data)
			end)
		end,
		on_stderr = function(_, data)
			vim.schedule(function()
				append_quarto_output(popup, data)
			end)
		end,
		on_exit = function(_, exit_code)
			vim.schedule(function()
				if exit_code == 0 then
					ProgressPopup.append_line(popup, "")
					ProgressPopup.append_line(popup, "  ✓ " .. (opts.success_msg or "Render complete"))
					ProgressPopup.append_line(popup, "  Press q or <Esc> to close")
					vim.notify(opts.success_msg or "Quarto render complete", vim.log.levels.INFO)
				else
					ProgressPopup.append_line(popup, "")
					ProgressPopup.append_line(
						popup,
						"  ✗ " .. (opts.failure_msg or ("Render failed (exit " .. exit_code .. ")"))
					)
					ProgressPopup.append_line(popup, "  Press q or <Esc> to close")
					vim.notify(
						opts.failure_msg or ("Quarto render failed (exit " .. exit_code .. ")"),
						vim.log.levels.ERROR
					)
				end
			end)
		end,
	}

	local job_id = vim.fn.jobstart(cmd, job_opts)
	if job_id <= 0 then
		ProgressPopup.append_line(popup, "  ✗ Failed to start Quarto (is it on PATH?)")
		vim.notify("Failed to start Quarto render job", vim.log.levels.ERROR)
	end
end

---Render the current Quarto document to a specific format.
---@param format string
---@param format_name string
---@return fun()
local function quarto_render_to_format(format, format_name)
	return function()
		local file = vim.fn.expand("%:p")
		if file == "" then
			vim.notify("No file to render", vim.log.levels.WARN)
			return
		end

		local cmd = { "quarto", "render", file, "--to", format }
		-- Keep LaTeX from pausing on errors (avoids interactive prompts).
		if format == "pdf" then
			table.insert(cmd, "--pdf-engine-opt=-interaction=nonstopmode")
			table.insert(cmd, "--pdf-engine-opt=-halt-on-error")
		end

		start_quarto_render_job(cmd, {
			title = "Quarto → " .. format_name,
			cwd = vim.fn.fnamemodify(file, ":h"),
			success_msg = format_name .. " render complete",
			failure_msg = format_name .. " render failed",
		})
	end
end

---Render all formats for the current file, or the whole Quarto project if present.
local function quarto_render_all()
	local file = vim.fn.expand("%:p")
	local start_dir = file ~= "" and vim.fn.fnamemodify(file, ":h") or vim.fn.getcwd()
	local project_root = find_quarto_project_root(start_dir)

	if project_root then
		start_quarto_render_job({ "quarto", "render" }, {
			title = "Quarto → Project",
			cwd = project_root,
			success_msg = "Project render complete",
			failure_msg = "Project render failed",
		})
		return
	end

	if file == "" or vim.fn.fnamemodify(file, ":e") ~= "qmd" then
		vim.notify(
			"No Quarto project (_quarto.yml) and no .qmd buffer to render",
			vim.log.levels.WARN
		)
		return
	end

	-- No project: render every format declared in the document YAML.
	local cmd = {
		"quarto",
		"render",
		file,
		"--pdf-engine-opt=-interaction=nonstopmode",
		"--pdf-engine-opt=-halt-on-error",
	}
	start_quarto_render_job(cmd, {
		title = "Quarto → All formats",
		cwd = vim.fn.fnamemodify(file, ":h"),
		success_msg = "All-format render complete",
		failure_msg = "All-format render failed",
	})
end

---List Quarto engine / preview processes that commonly leave preview exit code 1.
---@return string[]
local function list_quarto_engine_processes()
	local listed = vim.fn.systemlist(
		"pgrep -lf 'quartonotebookrunner|QuartoNotebookRunner|quarto preview' 2>/dev/null"
	)
	local lines = {}
	for _, line in ipairs(listed) do
		if line ~= "" then
			table.insert(lines, line)
		end
	end
	return lines
end

---Kill stale Quarto Julia notebook runners and preview jobs.
---Leaves interactive REPLs and unrelated Julia sessions alone.
local function kill_quarto_engine_workers()
	local ok_quarto, quarto = pcall(require, "quarto")
	if ok_quarto and quarto.quartoClosePreview then
		pcall(quarto.quartoClosePreview)
	end

	local before = list_quarto_engine_processes()
	if #before == 0 then
		vim.notify("No Quarto Julia runners or preview processes found", vim.log.levels.INFO)
		return
	end

	-- Narrow patterns: do not match ordinary REPL / studio Julia sessions.
	vim.fn.system(
		"pkill -f 'quartonotebookrunner|QuartoNotebookRunner' 2>/dev/null; "
			.. "pkill -f 'quarto preview' 2>/dev/null; true"
	)
	vim.wait(400)
	local after = list_quarto_engine_processes()
	local killed = math.max(0, #before - #after)
	if #after == 0 then
		vim.notify(
			string.format("Killed %d Quarto engine/preview process(es); retry <leader>Qp", killed),
			vim.log.levels.INFO
		)
	else
		vim.notify(
			string.format(
				"Killed %d Quarto process(es); %d still running — check :messages / Activity Monitor",
				killed,
				#after
			),
			vim.log.levels.WARN
		)
	end
end

---Toggle a vertical terminal: hide if visible, otherwise show/create.
local function toggle_terminal_vertical_smart()
	if vim.fn.mode() == "t" then
		vim.cmd("stopinsert")
	end

	for _, win in ipairs(vim.api.nvim_list_wins()) do
		local buf = vim.api.nvim_win_get_buf(win)
		if vim.api.nvim_buf_get_option(buf, "buftype") == "terminal" then
			pcall(vim.api.nvim_win_close, win, true)
			return
		end
	end

	local existing_terminal_buf = nil
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_is_loaded(buf) then
			if vim.api.nvim_buf_get_option(buf, "buftype") == "terminal" then
				existing_terminal_buf = buf
				break
			end
		end
	end

	if existing_terminal_buf then
		vim.cmd("vsplit")
		local win = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(win, existing_terminal_buf)
		vim.cmd("startinsert")
		return
	end

	local size = math.floor(vim.o.columns * 0.3)
	vim.cmd("ToggleTerm direction=vertical size=" .. size)
end

---Clear the first visible terminal buffer (or current one if already in terminal).
local function clear_terminal()
	local current_win = vim.api.nvim_get_current_win()
	local terminal_win = nil
	local terminal_buf = nil

	if vim.bo.buftype == "terminal" then
		terminal_win = current_win
		terminal_buf = vim.api.nvim_get_current_buf()
	else
		for _, win in ipairs(vim.api.nvim_list_wins()) do
			local buf = vim.api.nvim_win_get_buf(win)
			if vim.api.nvim_buf_get_option(buf, "buftype") == "terminal" then
				terminal_win = win
				terminal_buf = buf
				break
			end
		end
	end

	if not (terminal_win and terminal_buf) then
		print("No terminal window found - open a terminal first")
		return
	end

	local original_win = vim.api.nvim_get_current_win()
	vim.api.nvim_set_current_win(terminal_win)
	vim.cmd("startinsert")
	vim.api.nvim_feedkeys("clear", "t", false)
	vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<CR>", true, false, true), "t", false)

	if original_win ~= terminal_win then
		vim.schedule(function()
			pcall(vim.api.nvim_set_current_win, original_win)
		end)
	end
	print("Terminal cleared")
end

---Kill the first visible terminal buffer (or current one if already in terminal).
local function kill_terminal()
	local terminal_buf = nil

	if vim.bo.buftype == "terminal" then
		terminal_buf = vim.api.nvim_get_current_buf()
	else
		for _, win in ipairs(vim.api.nvim_list_wins()) do
			local buf = vim.api.nvim_win_get_buf(win)
			if vim.api.nvim_buf_get_option(buf, "buftype") == "terminal" then
				terminal_buf = buf
				break
			end
		end
	end

	if not terminal_buf then
		print("No terminal window found")
		return
	end

	vim.api.nvim_buf_delete(terminal_buf, { force = true })
	print("Terminal killed")
end

local julia_repl_terminal = nil

---Open a Julia REPL in a ToggleTerm window.
---@param direction "horizontal"|"vertical"|"float"
local function open_julia_repl(direction)
	local project_path = vim.fn.shellescape(vim.fn.getcwd())
	local julia_repl = create_terminal("julia --project=" .. project_path .. " --threads=auto", {
		direction = direction,
	})
	julia_repl_terminal = julia_repl
	julia_repl:toggle()
end

---Run a Julia command in a terminal using the current project.
---@param command string
---@return fun()
local function julia_command(command)
	return function()
		local project_path = vim.fn.shellescape(vim.fn.getcwd())
		local julia_cmd = "julia --project=" .. project_path .. " --threads=auto -e '" .. command .. "'"
		local terminal = create_terminal(julia_cmd, { direction = "horizontal", close_on_exit = false })
		terminal:toggle()
	end
end

local typst_project = require("core.typst-project")

---Compile the current Typst file to PDF using the CLI (`typst compile --root …`).
local function typst_compile_current()
	local current_file = vim.fn.expand("%:p")
	if current_file == "" then
		vim.notify("No file is currently open", vim.log.levels.ERROR)
		return
	end

	if vim.fn.fnamemodify(current_file, ":e") ~= "typ" then
		vim.notify("Current file is not a Typst file (.typ)", vim.log.levels.ERROR)
		return
	end

	local root, rel_input = typst_project.root_and_input(current_file)
	local cmd = { "typst", "compile", "--root", root, rel_input }
	local stderr_lines = {}

	vim.fn.jobstart(cmd, {
		stderr_buffered = true,
		on_stderr = function(_, data)
			if not data then
				return
			end
			for _, line in ipairs(data) do
				if line ~= "" then
					table.insert(stderr_lines, line)
				end
			end
		end,
		on_exit = function(_, exit_code)
			if exit_code == 0 then
				vim.notify("PDF compiled successfully", vim.log.levels.INFO)
			else
				local details = #stderr_lines > 0 and (": " .. table.concat(stderr_lines, "\n")) or ""
				vim.notify("Typst compilation failed" .. details, vim.log.levels.ERROR)
			end
		end,
	})
end

---Open ToggleTerm with `typst w` for the current Typst file.
local function typst_watch_current()
	local current_file = vim.fn.expand("%:p")
	if current_file == "" then
		vim.notify("No file is currently open", vim.log.levels.ERROR)
		return
	end

	if vim.fn.fnamemodify(current_file, ":e") ~= "typ" then
		vim.notify("Current file is not a Typst file (.typ)", vim.log.levels.ERROR)
		return
	end

	local root, rel_input = typst_project.root_and_input(current_file)
	local cmd = string.format('typst watch --root "%s" "%s"', root, rel_input)

	local Terminal = require("toggleterm.terminal").Terminal
	local typst_watch = Terminal:new({
		cmd = cmd,
		dir = root,
		hidden = true,
		direction = "horizontal",
		close_on_exit = false,
		on_open = function(_)
			vim.cmd("startinsert!")
		end,
	})
	typst_watch:toggle()
end

---Export the current Typst file to Word via Pandoc (`pandoc -f typst -t docx`).
---Uses `references.bib` or `<basename>.bib` beside the source when present.
---Preprocesses `@local/margin-todos` (`#flag`/`#todo`) via `scripts/typst-docx-prep.py`:
---  mode = "comments" -> preserves prose and converts `#flag`/`#todo` to native Word margin comments
---  mode = "clean"    -> unwraps `#flag` to plain prose and strips `#todo` items (submission-ready)
---Prefers `scripts/typst-reference.docx` and runs `typst-docx-layout.py` afterwards.
local function typst_export_docx_current(mode)
	mode = mode or "comments"
	local current_file = vim.fn.expand("%:p")
	if current_file == "" then
		vim.notify("No file is currently open", vim.log.levels.ERROR)
		return
	end

	if vim.fn.fnamemodify(current_file, ":e") ~= "typ" then
		vim.notify("Current file is not a Typst file (.typ)", vim.log.levels.ERROR)
		return
	end

	if vim.fn.executable("pandoc") ~= 1 then
		vim.notify("pandoc not found on PATH", vim.log.levels.ERROR)
		return
	end

	local suffix = mode == "clean" and "_clean.docx" or ".docx"
	local out_file = vim.fn.fnamemodify(current_file, ":r") .. suffix
	local dir = vim.fn.fnamemodify(current_file, ":p:h")
	local base = vim.fn.fnamemodify(current_file, ":t:r")
	local nvim_config = vim.fn.stdpath("config")
	local reference_doc = nvim_config .. "/scripts/typst-reference.docx"
	local layout_script = nvim_config .. "/scripts/typst-docx-layout.py"
	local prep_script = nvim_config .. "/scripts/typst-docx-prep.py"
	local comments_filter = nvim_config .. "/scripts/typst-docx-comments.lua"

	local input_for_pandoc = current_file
	local tmp_typ = dir .. "/._pandoc_" .. base .. ".typ"
	local tmp_json = dir .. "/._pandoc_" .. base .. "_comments.json"
	local tmp_manifest = dir .. "/._pandoc_" .. base .. "_temps.txt"
	local used_prep = false

	if vim.fn.filereadable(prep_script) == 1 and vim.fn.executable("python3") == 1 then
		local prep_cmd = {
			"python3",
			prep_script,
			current_file,
			tmp_typ,
			"--mode",
			mode,
			"--comments-json",
			tmp_json,
			"--temps-manifest",
			tmp_manifest,
		}
		local res = vim.system(prep_cmd, { text = true }):wait()
		if res.code == 0 and vim.fn.filereadable(tmp_typ) == 1 then
			input_for_pandoc = tmp_typ
			used_prep = true
		else
			vim.notify("typst-docx-prep.py failed: " .. (res.stderr or ""), vim.log.levels.WARN)
		end
	end

	local function cleanup_temps()
		if not used_prep then
			return
		end
		pcall(vim.fn.delete, tmp_typ)
		pcall(vim.fn.delete, tmp_json)
		if vim.fn.filereadable(tmp_manifest) == 1 then
			for _, line in ipairs(vim.fn.readfile(tmp_manifest)) do
				if line ~= "" then
					pcall(vim.fn.delete, line)
				end
			end
			pcall(vim.fn.delete, tmp_manifest)
		end
	end

	local cmd = {
		"pandoc",
		"-f",
		"typst",
		"-t",
		"docx",
		input_for_pandoc,
		"-o",
		out_file,
	}

	if used_prep and mode == "comments" and vim.fn.filereadable(comments_filter) == 1 then
		table.insert(cmd, "--lua-filter=" .. comments_filter)
	end

	if vim.fn.filereadable(reference_doc) == 1 then
		table.insert(cmd, "--reference-doc=" .. reference_doc)
	end

	local bib_candidates = {
		dir .. "/references.bib",
		vim.fn.fnamemodify(current_file, ":r") .. ".bib",
	}
	for _, bib in ipairs(bib_candidates) do
		if vim.fn.filereadable(bib) == 1 then
			table.insert(cmd, "--citeproc")
			table.insert(cmd, "--bibliography=" .. bib)
			break
		end
	end

	local job_opts = {
		cwd = dir,
		env = (used_prep and mode == "comments") and { TYPST_DOCX_COMMENTS_JSON = tmp_json } or nil,
		on_exit = function(_, exit_code)
			cleanup_temps()
			if exit_code ~= 0 then
				vim.notify("Failed to export DOCX (pandoc exit " .. exit_code .. ")", vim.log.levels.ERROR)
				return
			end

			local label = mode == "clean" and "Clean DOCX" or "DOCX (with Word comments)"
			if vim.fn.filereadable(layout_script) == 1 and vim.fn.executable("python3") == 1 then
				vim.fn.jobstart({ "python3", layout_script, out_file }, {
					on_exit = function(_, layout_code)
						if layout_code == 0 then
							vim.notify(label .. " exported: " .. out_file, vim.log.levels.INFO)
						else
							vim.notify(
								label .. " exported, but layout clean-up failed: " .. out_file,
								vim.log.levels.WARN
							)
						end
					end,
				})
			else
				vim.notify(label .. " exported: " .. out_file, vim.log.levels.INFO)
			end
		end,
		on_stderr = function(_, data)
			if data and #data > 0 then
				local msg = table.concat(data, " ")
				if vim.trim(msg) ~= "" then
					vim.notify("pandoc: " .. msg, vim.log.levels.WARN)
				end
			end
		end,
	}

	vim.fn.jobstart(cmd, job_opts)
end

-- ============================================================================
-- PLUGIN-DEPENDENT KEYMAPS
-- ============================================================================

local filetype_keymaps_group = vim.api.nvim_create_augroup("FiletypeKeymaps", { clear = true })

-- Buffer Operations (<leader>B)
map("n", "<leader>Bf", "<cmd>Telescope buffers<CR>", { desc = "Find buffers (Telescope)" })
map("n", "<leader>Bp", "<cmd>BufferLinePick<CR>", { desc = "Pick buffer" })
map("n", "<leader>Bb", buffer_operation("BufferLineCyclePrev", "bprevious"), { desc = "Previous buffer" })
map("n", "<leader>Bn", buffer_operation("BufferLineCycleNext", "bnext"), { desc = "Next buffer" })
map("n", "<leader>Bq", buffer_operation("BufferLineClose", "bdelete"), { desc = "Close buffer" })
map("n", "<leader>Bl", "<cmd>ls!<CR>", { desc = "List all buffers (including unlisted)" })

-- Toggle Zen Mode
map("n", "<leader>Yz", toggle_zen_mode, { desc = "Toggle Zen Mode" })

-- Theme management (deferred)
local function show_theme_picker()
	vim.defer_fn(function()
		local ok, ThemeManager = pcall(require, "core.theme-manager")
		if ok and ThemeManager.show_theme_picker then
			ThemeManager.show_theme_picker()
		else
			vim.notify("Theme Picker not available", vim.log.levels.WARN)
		end
	end, 50)
end

local function cycle_colorscheme()
	vim.defer_fn(function()
		local ok, ThemeManager = pcall(require, "core.theme-manager")
		if ok and ThemeManager.cycle_theme then
			ThemeManager.cycle_theme()
		else
			local colorschemes = { "catppuccin", "onedark", "tokyonight", "nord", "github_dark" }
			local current = vim.g.colors_name or "default"
			local current_index = 1
			for i, scheme in ipairs(colorschemes) do
				if scheme == current then
					current_index = i
					break
				end
			end
			local next_index = current_index % #colorschemes + 1
			local next_scheme = colorschemes[next_index]
			local success = pcall(vim.cmd.colorscheme, next_scheme)
			if success then
				vim.notify("Switched to " .. next_scheme .. " theme", vim.log.levels.INFO)
			else
				vim.notify("Failed to switch to " .. next_scheme .. " theme", vim.log.levels.WARN)
			end
		end
	end, 50)
end

map("n", "<leader>Yc", cycle_colorscheme, { desc = "Cycle themes" })
map("n", "<leader>YTp", show_theme_picker, { desc = "Theme picker" })
map("n", "<leader>YTs", function()
	local current = vim.g.colors_name or "default"
	vim.notify("Current theme: " .. current, vim.log.levels.INFO)
end, { desc = "Show current theme" })

-- CodeCompanion / AI (<leader>A)
map("n", "<leader>Ac", safe_cmd("CodeCompanionChat"), { desc = "AI: Chat (default adapter)" })
map("n", "<leader>At", safe_cmd("CodeCompanionChat Toggle"), { desc = "AI: Toggle chat" })
map("n", "<leader>Ad", safe_cmd("CodeCompanionChat Debug"), { desc = "AI: Chat debug" })
map("n", "<leader>Ao", safe_cmd("CodeCompanionChat adapter=ollama"), { desc = "AI: Chat (Ollama)" })

-- File tree / Telescope / Search
map("n", "<leader>e", "<cmd>NvimTreeToggle<CR>", { desc = "Toggle file tree" })
map("n", "<leader>f", function()
	local ok, picker = pcall(require, "core.modified-file-picker")
	if not ok then
		vim.notify("Modified file picker not found", vim.log.levels.WARN)
		return
	end
	picker.open()
end, { desc = "Find files (newest modified first)" })
map("n", "<leader>R", "<cmd>Telescope frecency<CR>", { desc = "Find files (by frequency/recency)" })
map("n", "<leader>Rf", "<cmd>Telescope frecency<CR>", { desc = "Find files (frecency)" })
map("n", "<leader>Rr", function()
	require("telescope").extensions.frecency.frecency()
end, { desc = "Refresh frecency database" })
map("n", "<leader>Rd", function()
	local db_root = vim.fn.stdpath("state")
	print("Frecency DB root: " .. db_root)
	print("  - " .. db_root .. "/file_frecency.bin")
	print("  - " .. db_root .. "/file_frecency_v2.bin")
end, { desc = "Show frecency database location" })
map("n", "<leader>Rb", function()
	local db_root = vim.fn.stdpath("state")
	vim.fn.delete(db_root .. "/file_frecency.bin")
	vim.fn.delete(db_root .. "/file_frecency_v2.bin")
	vim.fn.delete(db_root .. "/file_frecency.bin.lock")
	vim.fn.delete(db_root .. "/file_frecency_v2.bin.lock")
	print("Frecency database deleted. It will rebuild as you use it.")
end, { desc = "Rebuild frecency database" })

-- Git
map("n", "<leader>Gs", safe_cmd("!git status"), { desc = "Git Status" })
map("n", "<leader>Gp", safe_cmd("!git pull"), { desc = "Git Pull" })

map("n", "<leader>Gg", function()
	local lazygit = create_terminal("lazygit", {
		dir = "git_dir",
		direction = "float",
		float_opts = {
			border = "curved",
			width = function()
				return math.floor(vim.o.columns * 0.9)
			end,
			height = function()
				return math.floor(vim.o.lines * 0.9)
			end,
		},
		close_on_exit = true,
		env = {
			TERM = "xterm-256color",
			COLORTERM = "truecolor",
			EDITOR = "nvim --clean",
			GIT_EDITOR = "nvim --clean",
			NVIM = "",
			NVIM_LISTEN_ADDRESS = "",
		},
		on_open = function(term)
			vim.cmd("startinsert!")
			vim.keymap.set("t", "<esc>", "<esc>", { buffer = term.bufnr })
		end,
		on_close = function()
			vim.cmd("stopinsert")
		end,
	})
	lazygit:toggle()
end, { desc = "LazyGit" })

-- Terminal

---Find a running Julia terminal job and return its channel id.
---Prefers terminal buffers whose name includes "julia".
---@return integer|nil
local function get_julia_terminal_job_id()
	if julia_repl_terminal and julia_repl_terminal.bufnr and vim.api.nvim_buf_is_valid(julia_repl_terminal.bufnr) then
		local job_id = vim.b[julia_repl_terminal.bufnr].terminal_job_id
		if type(job_id) == "number" and job_id > 0 then
			return job_id
		end
	end

	local fallback_job_id = nil

	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == "terminal" then
			local job_id = vim.b[buf].terminal_job_id
			if type(job_id) == "number" and job_id > 0 then
				local name = vim.api.nvim_buf_get_name(buf) or ""
				if name:match("julia") then
					return job_id
				end
				fallback_job_id = fallback_job_id or job_id
			end
		end
	end

	return fallback_job_id
end

---Send text to the Julia REPL as bracketed paste.
---This prevents REPL line-editing features from mutating the payload (e.g. auto-closing `[`).
---@param text string
---@return boolean sent
local function send_to_julia_repl(text)
	local job_id = get_julia_terminal_job_id()
	if not job_id then
		vim.notify("No Julia terminal found (open one with <leader>Jr*)", vim.log.levels.WARN)
		return false
	end

	-- Bracketed paste: https://invisible-island.net/xterm/ctlseqs/ctlseqs.html (2004/2005)
	local payload = "\27[200~" .. text .. "\27[201~"
	local ok, err = pcall(vim.api.nvim_chan_send, job_id, payload)
	if not ok then
		vim.notify("Julia REPL send failed: " .. tostring(err), vim.log.levels.ERROR)
	end
	return ok
end

---Send whole lines in buffer order, even when the selection runs upwards.
local function send_julia_lines()
	local bufnr = vim.api.nvim_get_current_buf()
	local win = vim.api.nvim_get_current_win()
	if not vim.api.nvim_buf_is_valid(bufnr) or not vim.api.nvim_win_is_valid(win) then
		return
	end

	-- The v mark tracks the live Visual anchor and equals the cursor in Normal mode.
	local anchor, cursor = vim.fn.line("v"), vim.fn.line(".")
	local first, last = math.min(anchor, cursor), math.max(anchor, cursor)
	local lines = vim.api.nvim_buf_get_lines(bufnr, first - 1, last, false)
	if not send_to_julia_repl(table.concat(lines, "\n") .. "\n") then
		return
	end

	if vim.fn.mode() == "n" then
		pcall(vim.cmd, "normal! j")
	else
		vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
		local next_line = math.min(last + 1, vim.api.nvim_buf_line_count(bufnr))
		vim.api.nvim_win_set_cursor(win, { next_line, 0 })
	end
end

---True when `line` starts a VS Code–style cell marker (`# %%`, `#%%`, optional spaces).
---@param line string|nil
---@return boolean
local function is_percent_cell_marker_line(line)
	if not line then
		return false
	end
	return line:match("^#%s*%%%%") ~= nil
end

---Bounds of the `# %%` cell containing `current_line` (body only, markers excluded).
---@param lines string[]
---@param current_line integer
---@return integer|nil body_start
---@return integer|nil body_end
---@return integer|nil jump_after_send first line of the next cell body, if any
local function resolve_percent_cell_range(lines, current_line)
	if current_line < 1 or current_line > #lines then
		return nil, nil, nil
	end

	local any_marker = false
	for i = 1, #lines do
		if is_percent_cell_marker_line(lines[i]) then
			any_marker = true
			break
		end
	end
	if not any_marker then
		return nil, nil, nil
	end

	if is_percent_cell_marker_line(lines[current_line]) then
		local body_start = current_line + 1
		local body_end = #lines
		for j = current_line + 1, #lines do
			if is_percent_cell_marker_line(lines[j]) then
				body_end = j - 1
				break
			end
		end
		if body_start > body_end then
			return nil, nil, nil
		end
		local jump_after = nil
		for j = body_end + 1, #lines do
			if is_percent_cell_marker_line(lines[j]) then
				jump_after = j + 1
				break
			end
		end
		if jump_after and jump_after > #lines then
			jump_after = nil
		end
		return body_start, body_end, jump_after
	end

	local prev_marker = nil
	for i = current_line - 1, 1, -1 do
		if is_percent_cell_marker_line(lines[i]) then
			prev_marker = i
			break
		end
	end

	local body_start = prev_marker and (prev_marker + 1) or 1

	local next_marker = nil
	for j = current_line + 1, #lines do
		if is_percent_cell_marker_line(lines[j]) then
			next_marker = j
			break
		end
	end

	local body_end = next_marker and (next_marker - 1) or #lines

	if body_start > body_end or current_line < body_start or current_line > body_end then
		return nil, nil, nil
	end

	local jump_after = nil
	if next_marker then
		jump_after = next_marker + 1
		if jump_after > #lines then
			jump_after = nil
		end
	end

	return body_start, body_end, jump_after
end

---Send the current code block to ToggleTerm (best effort).
---Supports Quarto/R Markdown fences (```{...}), VS Code–style cells (`# %%`), and header blocks (## ...).
local function send_current_code_block()
	local bufnr = vim.api.nvim_get_current_buf()
	local cursor = vim.api.nvim_win_get_cursor(0)
	local current_line = cursor[1]
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)

	local start_line = nil
	local end_line = nil
	local block_type = nil -- "fenced" | "percent" | "header"
	local percent_jump = nil

	local fenced_start = nil
	local fenced_end = nil

	for i = current_line, 1, -1 do
		if lines[i] and lines[i]:match("^```{.*}") then
			fenced_start = i
			break
		end
	end

	if fenced_start then
		for i = current_line, #lines do
			if lines[i] and lines[i]:match("^```%s*$") then
				fenced_end = i
				break
			end
		end
	end

	if fenced_start and fenced_end and current_line > fenced_start and current_line < fenced_end then
		start_line = fenced_start
		end_line = fenced_end
		block_type = "fenced"
	else
		local ps, pe, pj = resolve_percent_cell_range(lines, current_line)
		if ps and pe then
			start_line = ps
			end_line = pe
			block_type = "percent"
			percent_jump = pj
		else
			local header_start = nil
			local header_end = nil

			for i = current_line, 1, -1 do
				if lines[i] and lines[i]:match("^##") then
					header_start = i
					break
				end
			end

			if header_start then
				for i = header_start + 1, #lines do
					if lines[i] and lines[i]:match("^##") then
						header_end = i - 1
						break
					end
				end
				if not header_end then
					header_end = #lines
				end
			end

			if header_start and header_end and current_line >= header_start and current_line <= header_end then
				start_line = header_start
				end_line = header_end
				block_type = "header"
			end
		end
	end

	if not (start_line and end_line and start_line <= end_line) then
		vim.notify("No code block found around cursor", vim.log.levels.WARN)
		return
	end

	local selection_start, selection_end
	if block_type == "fenced" then
		selection_start = start_line + 1
		selection_end = end_line - 1
	elseif block_type == "percent" then
		selection_start = start_line
		selection_end = end_line
	else
		selection_start = start_line
		selection_end = end_line
	end

	if selection_start > selection_end then
		vim.notify("Empty code block", vim.log.levels.WARN)
		return
	end

	local code_lines = {}
	for i = selection_start, selection_end do
		code_lines[#code_lines + 1] = lines[i] or ""
	end
	if not send_to_julia_repl(table.concat(code_lines, "\n") .. "\n") then
		return
	end

	local next_block_start = nil
	if block_type == "percent" and percent_jump then
		next_block_start = percent_jump
	else
		local search_start = end_line + 1

		for i = search_start, #lines do
			if lines[i] and lines[i]:match("^```{.*}") then
				next_block_start = i + 1
				break
			end
		end

		if not next_block_start then
			for i = search_start, #lines do
				if lines[i] and is_percent_cell_marker_line(lines[i]) then
					next_block_start = i + 1
					break
				end
			end
		end

		if not next_block_start then
			for i = search_start, #lines do
				if lines[i] and lines[i]:match("^##") then
					next_block_start = i
					break
				end
			end
		end
	end

	if next_block_start then
		vim.api.nvim_win_set_cursor(0, { next_block_start, 0 })
	end
end

---Yank the current code chunk (fenced or `# %%` cell), excluding delimiter lines.
---Supports Quarto (```{lang}), Markdown fences (```lang / ```), and VS Code–style `# %%` cells.
local function yank_code_chunk()
	local bufnr = vim.api.nvim_get_current_buf()
	local cursor = vim.api.nvim_win_get_cursor(0)
	local current_line = cursor[1]
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)

	local fenced_start = nil
	local fenced_end = nil

	local function is_opening_delimiter(line)
		if not line then
			return false
		end
		if line:match("^```{.*}") then
			return true
		end
		return line:match("^```") ~= nil
	end

	local function is_closing_delimiter(line)
		if not line then
			return false
		end
		return line:match("^```%s*$") ~= nil
	end

	local is_on_opening = is_opening_delimiter(lines[current_line])
	local is_on_closing = is_closing_delimiter(lines[current_line])

	if is_on_opening then
		fenced_start = current_line
	elseif is_on_closing then
		for i = current_line - 1, 1, -1 do
			if is_opening_delimiter(lines[i]) then
				fenced_start = i
				break
			end
		end
		if fenced_start then
			fenced_end = current_line
		end
	else
		for i = current_line, 1, -1 do
			if is_opening_delimiter(lines[i]) then
				fenced_start = i
				break
			end
		end
	end

	if fenced_start and not fenced_end then
		for i = fenced_start + 1, #lines do
			if is_closing_delimiter(lines[i]) then
				fenced_end = i
				break
			end
		end
	end

	if fenced_start and fenced_end and fenced_start < fenced_end then
		local code_start = fenced_start + 1
		local code_end = fenced_end - 1
		if code_start > code_end then
			vim.notify("Empty code chunk", vim.log.levels.WARN)
			return
		end

		local code_lines = {}
		for i = code_start, code_end do
			table.insert(code_lines, lines[i])
		end
		local code_content = table.concat(code_lines, "\n") .. "\n"

		vim.fn.setreg('"', code_content)
		vim.fn.setreg("+", code_content)
		vim.fn.setreg("*", code_content)

		vim.notify(
			("Yanked code chunk (%d lines)"):format(code_end - code_start + 1),
			vim.log.levels.INFO
		)
		return
	end

	local ps, pe = resolve_percent_cell_range(lines, current_line)
	if ps and pe then
		local code_lines = {}
		for i = ps, pe do
			table.insert(code_lines, lines[i])
		end
		local code_content = table.concat(code_lines, "\n") .. "\n"

		vim.fn.setreg('"', code_content)
		vim.fn.setreg("+", code_content)
		vim.fn.setreg("*", code_content)

		vim.notify(
			("Yanked code chunk (%d lines)"):format(pe - ps + 1),
			vim.log.levels.INFO
		)
		return
	end

	vim.notify("No code chunk found around cursor", vim.log.levels.WARN)
end

---Open ToggleTerm with a consistent direction/size.
---@param direction "horizontal"|"vertical"|"float"
---@param size integer|nil
local function open_terminal(direction, size)
	if direction == "horizontal" then
		vim.cmd("ToggleTerm direction=horizontal size=" .. tostring(size or 15))
		return
	end

	if direction == "vertical" then
		local width = size or math.floor(vim.o.columns * 0.3)
		vim.cmd("ToggleTerm direction=vertical size=" .. tostring(width))
		return
	end

	vim.cmd("ToggleTerm direction=float")
end

map("n", "<C-t>", "<esc><cmd>ToggleTerm<CR>", { desc = "Toggle terminal" })
map("t", "<C-t>", "<C-\\><C-N><cmd>ToggleTerm<CR>", { desc = "Toggle terminal from terminal" })
map("t", "<Esc>", "<C-\\><C-N>", { desc = "Exit terminal mode" })

map("n", "<C-i>", send_julia_lines, { desc = "Send current line to Julia REPL" })
map("x", "<C-i>", send_julia_lines, { desc = "Send selected lines to Julia REPL" })
map("n", "<C-c>", send_current_code_block, { desc = "Send current code block to Julia REPL" })

map("n", "yic", yank_code_chunk, { desc = "Yank code chunk" })

map({ "n", "t" }, "<A-1>", function()
	open_terminal("horizontal", 15)
end, { desc = "Terminal horizontal (15 lines)" })
map({ "n", "t" }, "<A-2>", function()
	open_terminal("vertical")
end, { desc = "Terminal vertical" })
map({ "n", "t" }, "<A-3>", function()
	open_terminal("float")
end, { desc = "Terminal float" })

map({ "n", "t" }, "<M-1>", function()
	open_terminal("horizontal", 15)
end, { desc = "Terminal horizontal (15 lines, Meta)" })
map({ "n", "t" }, "<M-2>", function()
	open_terminal("vertical")
end, { desc = "Terminal vertical (Meta)" })
map({ "n", "t" }, "<M-3>", function()
	open_terminal("float")
end, { desc = "Terminal float (Meta)" })

map({ "n", "t" }, "<leader>Tt", toggle_terminal_vertical_smart, { desc = "Toggle terminal (vertical)" })
map({ "n", "t" }, "<leader>Th", function()
	vim.cmd("ToggleTerm direction=horizontal size=15")
end, { desc = "Terminal horizontal" })
map({ "n", "t" }, "<leader>Tv", function()
	local size = math.floor(vim.o.columns * 0.3)
	vim.cmd("ToggleTerm direction=vertical size=" .. size)
end, { desc = "Terminal vertical" })
map({ "n", "t" }, "<leader>Tf", function()
	vim.cmd("ToggleTerm direction=float")
end, { desc = "Terminal float" })
map("n", "<leader>Tk", clear_terminal, { desc = "Clear terminal" })
map("n", "<leader>Td", kill_terminal, { desc = "Kill terminal" })

-- Search (Telescope)
map("n", "<leader>g", function()
	local ok, builtin = pcall(require, "telescope.builtin")
	if not ok then
		vim.notify("telescope.nvim not available", vim.log.levels.WARN)
		return
	end
	builtin.live_grep({ cwd = get_project_root() })
end, { desc = "Grep in project" })

map("n", "<leader>Sp", function()
	local ok, builtin = pcall(require, "telescope.builtin")
	if not ok then
		vim.notify("telescope.nvim not available", vim.log.levels.WARN)
		return
	end
	builtin.live_grep({ cwd = get_project_root() })
end, { desc = "Search in project" })

map("n", "<leader>Sw", function()
	local ok, builtin = pcall(require, "telescope.builtin")
	if not ok then
		vim.notify("telescope.nvim not available", vim.log.levels.WARN)
		return
	end
	builtin.live_grep({ cwd = vim.loop.cwd() or vim.fn.getcwd() })
end, { desc = "Search in working directory" })

map("n", "<leader>Sh", function()
	local ok, builtin = pcall(require, "telescope.builtin")
	if not ok then
		vim.notify("telescope.nvim not available", vim.log.levels.WARN)
		return
	end
	local home = vim.loop.os_homedir() or vim.fn.expand("~")
	builtin.live_grep({ search_dirs = { home } })
end, { desc = "Search in home directory" })

map("n", "<leader>Sc", function()
	local ok, builtin = pcall(require, "telescope.builtin")
	if not ok then
		vim.notify("telescope.nvim not available", vim.log.levels.WARN)
		return
	end
	builtin.live_grep({ cwd = vim.fn.stdpath("config") })
end, { desc = "Search in config" })

map("n", "<leader>Sf", function()
	local ok, builtin = pcall(require, "telescope.builtin")
	if not ok then
		vim.notify("telescope.nvim not available", vim.log.levels.WARN)
		return
	end

	local current_file = vim.fn.expand("%:p")
	if current_file ~= "" then
		local current_dir = vim.fn.fnamemodify(current_file, ":h")
		builtin.live_grep({ cwd = current_dir })
	else
		builtin.live_grep()
	end
end, { desc = "Search in current file directory" })

-- Config (Telescope)
map("n", "<leader>Cf", function()
	local config_path = vim.fn.stdpath("config")
	vim.cmd("Telescope find_files cwd=" .. config_path)
end, { desc = "Find config files" })

map("n", "<leader>Cg", function()
	local ok, builtin = pcall(require, "telescope.builtin")
	if not ok then
		vim.notify("telescope.nvim not available", vim.log.levels.WARN)
		return
	end
	builtin.live_grep({ cwd = vim.fn.stdpath("config") })
end, { desc = "Grep config files" })

-- Trouble diagnostics
map("n", "<leader>Xw", ":TroubleToggle workspace_diagnostics<CR>", { desc = "Workspace Diagnostics" })
map("n", "<leader>Xd", ":TroubleToggle document_diagnostics<CR>", { desc = "Document Diagnostics" })
map("n", "<leader>Xl", ":TroubleToggle loclist<CR>", { desc = "Location List" })
map("n", "<leader>Xq", ":TroubleToggle quickfix<CR>", { desc = "Quickfix" })

-- Mason
map("n", "<leader>Mm", "<cmd>Mason<CR>", { desc = "Open Mason" })
map("n", "<leader>Mi", "<cmd>MasonInstall<CR>", { desc = "Install Package" })
map("n", "<leader>Mu", "<cmd>MasonUninstall<CR>", { desc = "Uninstall Package" })
map("n", "<leader>Ml", "<cmd>MasonLog<CR>", { desc = "View Mason Log" })
map("n", "<leader>Mh", "<cmd>MasonHelp<CR>", { desc = "Mason Help" })

map("n", "<leader>Lm", "<cmd>Mason<CR>", { desc = "LSP: Open Mason" })

-- Markdown preview
map("n", "<leader>Kp", "<cmd>MarkdownPreview<CR>", { desc = "Start Markdown Preview" })
map("n", "<leader>Ks", "<cmd>MarkdownPreviewStop<CR>", { desc = "Stop Markdown Preview" })
map("n", "<leader>Kv", "<cmd>MarkdownPreviewToggle<CR>", { desc = "Toggle Markdown Preview" })

-- Markdown media previews (image.nvim cursor popup + attachment open)
map("n", "<leader>Ki", function()
	local ok, img = pcall(require, "plugins.vim-ui-img")
	if not ok or not img then
		vim.notify("media preview helper not available", vim.log.levels.WARN)
		return
	end
	img.refresh()
end, { desc = "Refresh media cursor preview" })

map("n", "<leader>Kx", function()
	local ok, img = pcall(require, "plugins.vim-ui-img")
	if not ok or not img then
		return
	end
	img.clear(false)
end, { desc = "Clear media previews" })

map("n", "<leader>Ko", function()
	local ok, img = pcall(require, "plugins.vim-ui-img")
	if not ok or not img then
		vim.notify("media preview helper not available", vim.log.levels.WARN)
		return
	end
	img.open_external()
end, { desc = "Open image/PDF attachment externally" })

-- Quarto
map("n", "<leader>Qp", quarto_operation("quartoPreview"), { desc = "Quarto preview" })
map("n", "<leader>Qc", quarto_operation("quartoClosePreview"), { desc = "Close Quarto preview" })
map("n", "<leader>Qk", kill_quarto_engine_workers, { desc = "Kill Quarto Julia workers" })
map("n", "<leader>QRh", quarto_render_to_format("html", "HTML"), { desc = "Render to HTML" })
map("n", "<leader>QRp", quarto_render_to_format("pdf", "PDF"), { desc = "Render to PDF" })
map("n", "<leader>QRw", quarto_render_to_format("docx", "Word"), { desc = "Render to Word" })
map("n", "<leader>QRa", quarto_render_all, { desc = "Render all formats / project" })

-- Julia
map("n", "<leader>Jrh", function()
	open_julia_repl("horizontal")
end, { desc = "Julia REPL (horizontal)" })

map("n", "<leader>Jrv", function()
	open_julia_repl("vertical")
end, { desc = "Julia REPL (vertical)" })

map("n", "<leader>Jrf", function()
	open_julia_repl("float")
end, { desc = "Julia REPL (floating)" })

map("n", "<leader>Jp", julia_command("using Pkg; Pkg.status()"), { desc = "Julia: Project status" })
map("n", "<leader>Ji", julia_command("using Pkg; Pkg.instantiate()"), { desc = "Julia: Instantiate project" })
map("n", "<leader>Ju", julia_command("using Pkg; Pkg.update()"), { desc = "Julia: Update project" })
map("n", "<leader>Jt", julia_command("using Pkg; Pkg.test()"), { desc = "Julia: Run tests" })
map("n", "<leader>Jd", julia_command("using Pkg; using Documenter; makedocs()"), { desc = "Julia: Generate docs" })

-- Filetype-specific (localleader) mappings
vim.api.nvim_create_autocmd("FileType", {
	group = filetype_keymaps_group,
	pattern = "tex",
	desc = "VimTeX localleader mappings",
	callback = function(args)
		local bufnr = args.buf
		if not vim.api.nvim_buf_is_valid(bufnr) then
			return
		end

		-- Ensure VimTeX is loaded before setting <Plug> mappings.
		vim.cmd("silent! packadd vimtex")

		map("n", "<localleader>ll", "<Plug>(vimtex-compile)", { buffer = bufnr, desc = "Toggle continuous compilation (latexmk)" })
		map("n", "<localleader>lb", "<Plug>(vimtex-compile-ss)", {
			buffer = bufnr,
			desc = "Compile once (latexmk)",
		})
		map("n", "<localleader>lv", "<Plug>(vimtex-view)", { buffer = bufnr, desc = "View PDF" })
		map("n", "<localleader>lk", "<Plug>(vimtex-stop)", { buffer = bufnr, desc = "Stop" })
		map("n", "<localleader>lK", "<Plug>(vimtex-stop-all)", { buffer = bufnr, desc = "Stop all" })
		map("n", "<localleader>lc", "<Plug>(vimtex-clean)", { buffer = bufnr, desc = "Clean aux" })
		map("n", "<localleader>lC", "<Plug>(vimtex-clean-full)", { buffer = bufnr, desc = "Clean full" })
		map("n", "<localleader>le", "<Plug>(vimtex-errors)", { buffer = bufnr, desc = "Errors" })
		map("n", "<localleader>lo", "<Plug>(vimtex-compile-output)", { buffer = bufnr, desc = "Output" })
		map("n", "<localleader>lg", "<Plug>(vimtex-status)", { buffer = bufnr, desc = "Status" })
		map("n", "<localleader>lG", "<Plug>(vimtex-status-all)", { buffer = bufnr, desc = "Status all" })
		map("n", "<localleader>lt", "<Plug>(vimtex-toc-open)", { buffer = bufnr, desc = "TOC" })
		map("n", "<localleader>lT", "<Plug>(vimtex-toc-toggle)", { buffer = bufnr, desc = "TOC toggle" })
		map("n", "<localleader>lq", "<Plug>(vimtex-log)", { buffer = bufnr, desc = "Log" })
		map("n", "<localleader>li", "<Plug>(vimtex-info)", { buffer = bufnr, desc = "Info" })
		map("n", "<localleader>lI", "<Plug>(vimtex-info-full)", { buffer = bufnr, desc = "Info full" })
		map("n", "<localleader>lx", "<Plug>(vimtex-reload)", { buffer = bufnr, desc = "Reload" })
		map("n", "<localleader>lX", "<Plug>(vimtex-reload-state)", { buffer = bufnr, desc = "Reload state" })
		map("n", "<localleader>la", "<Plug>(vimtex-context-menu)", { buffer = bufnr, desc = "Context menu" })
		map("n", "<localleader>lm", "<Plug>(vimtex-imaps-list)", { buffer = bufnr, desc = "Insert mode maps" })
	end,
})

vim.api.nvim_create_autocmd("FileType", {
	group = filetype_keymaps_group,
	pattern = { "typst", "typ" },
	desc = "Typst localleader mappings",
	callback = function(args)
		local bufnr = args.buf
		if not vim.api.nvim_buf_is_valid(bufnr) then
			return
		end

		map("n", "<localleader>tp", function()
			if vim.fn.exists(":TypstPreviewToggle") == 2 then
				pcall(vim.cmd, "TypstPreviewToggle")
				return
			end
			local ok = pcall(require, "typst-preview")
			if not ok then
				vim.notify("typst-preview.nvim not available", vim.log.levels.WARN)
			end
		end, { buffer = bufnr, desc = "Typst preview: Toggle" })

		map("n", "<localleader>ts", function()
			if vim.fn.exists(":TypstPreviewSyncCursor") == 2 then
				pcall(vim.cmd, "TypstPreviewSyncCursor")
				return
			end
			local ok, tp = pcall(require, "typst-preview")
			if ok and tp.sync_with_cursor then
				pcall(tp.sync_with_cursor)
				return
			end
			vim.notify("Typst preview sync not available", vim.log.levels.WARN)
		end, { buffer = bufnr, desc = "Typst preview: Sync cursor" })

		map("n", "<localleader>tt", function()
			require("core.typst-toc").toggle(bufnr)
		end, { buffer = bufnr, desc = "TOC & TODOs toggle" })

		map("n", "<localleader>tc", typst_compile_current, { buffer = bufnr, desc = "Compile PDF (typst c)" })

		map("n", "<localleader>tw", typst_watch_current, { buffer = bufnr, desc = "Watch file (typst w)" })

		map("n", "<localleader>td", function()
			typst_export_docx_current("comments")
		end, {
			buffer = bufnr,
			desc = "Export DOCX (with Word comments)",
		})

		map("n", "<localleader>tD", function()
			typst_export_docx_current("clean")
		end, {
			buffer = bufnr,
			desc = "Export clean DOCX (no TODOs)",
		})
	end,
})

-- Backfill filetype keymaps for buffers already loaded before this deferred module ran
-- (e.g. files opened directly on startup like `nvim file.typ` or `nvim paper.tex`).
for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
	if vim.api.nvim_buf_is_loaded(bufnr) then
		local ft = vim.bo[bufnr].filetype
		if ft ~= "" then
			vim.api.nvim_buf_call(bufnr, function()
				vim.api.nvim_exec_autocmds("FileType", {
					group = filetype_keymaps_group,
					pattern = ft,
					modeline = false,
				})
			end)
		end
	end
end

-- Obsidian
map("n", "<leader>On", obsidian_operation("new_note"), { desc = "New Obsidian note" })
map("n", "<leader>Ol", obsidian_operation("insert_link"), { desc = "Insert Obsidian link" })
map("n", "<leader>Of", obsidian_operation("follow_link"), { desc = "Follow Obsidian link" })
map("n", "<leader>Oc", obsidian_operation("toggle_checkbox"), { desc = "Toggle Obsidian checkbox" })
map("n", "<leader>Ob", obsidian_operation("show_backlinks"), { desc = "Show Obsidian backlinks" })
map("n", "<leader>Og", obsidian_operation("show_outgoing_links"), { desc = "Show Obsidian outgoing links" })

map("n", "<leader>Oo", function()
	local ok, telescope = pcall(require, "telescope.builtin")
	if not ok then
		vim.notify("telescope.nvim not available", vim.log.levels.WARN)
		return
	end

	local vault_path = get_obsidian_vault_path()
	if not vault_path then
		vim.notify("Obsidian vault path not available", vim.log.levels.ERROR)
		return
	end

	telescope.find_files({
		cwd = vault_path,
		prompt_title = "Obsidian Vault",
	})
end, { desc = "Find files in Obsidian vault" })

map("n", "<leader>Ot", safe_cmd("ObsidianTemplate"), { desc = "Insert Obsidian template" })
map("n", "<leader>ON", safe_cmd("ObsidianNewFromTemplate"), { desc = "New note from template" })
map("n", "<leader>Op", paste_obsidian_image, { desc = "Paste image and add two lines" })
map("n", "<leader>Ov", "<cmd>MarkdownPreviewToggle<CR>", { desc = "Toggle Obsidian preview" })
local function obsidian_vault_sync_mod()
	local sync = package.loaded["core.obsidian-vault-sync"]
	if sync and type(sync.get) == "function" then
		return sync.get()
	end
	if sync and type(sync.toggle_sync) == "function" then
		return sync
	end
	if sync then
		package.loaded["core.obsidian-vault-sync"] = nil
	end
	sync = require("core.obsidian-vault-sync")
	if type(sync.get) == "function" then
		return sync.get()
	end
	sync.install()
	return sync
end

map("n", "<leader>Os", function()
	local ok, sync = pcall(obsidian_vault_sync_mod)
	if not ok or not sync then
		vim.notify("Obsidian vault sync module not available", vim.log.levels.WARN)
		return
	end
	vim.notify(table.concat(sync.status_lines(), "\n"), vim.log.levels.INFO, { title = "Obsidian vault sync" })
end, { desc = "Obsidian sync status" })
map("n", "<leader>OS", function()
	local ok, sync = pcall(obsidian_vault_sync_mod)
	if not ok or not sync then
		vim.notify("Obsidian vault sync module not available", vim.log.levels.WARN)
		return
	end
	sync.toggle_sync()
end, { desc = "Toggle headless Obsidian sync" })

-- Obsidian callouts
-- Insert Obsidian-style callout blocks (https://help.obsidian.md/callouts).
-- The `!` sub-prefix mirrors the `[!type]` syntax used in callouts.
-- Normal mode: insert an empty callout below the current line and place the
--   cursor inside the body, ready for typing.
-- Visual mode: wrap the selected lines inside a callout block.

---List of Obsidian callout types mapped to a sub-key under `<leader>O!`.
---@type { key: string, type: string, desc: string }[]
local obsidian_callouts = {
	{ key = "n", type = "note",     desc = "Note" },
	{ key = "a", type = "abstract", desc = "Abstract" },
	{ key = "i", type = "info",     desc = "Info" },
	{ key = "o", type = "todo",     desc = "Todo" },
	{ key = "t", type = "tip",      desc = "Tip" },
	{ key = "s", type = "success",  desc = "Success" },
	{ key = "q", type = "question", desc = "Question" },
	{ key = "w", type = "warning",  desc = "Warning" },
	{ key = "f", type = "failure",  desc = "Failure" },
	{ key = "d", type = "danger",   desc = "Danger" },
	{ key = "b", type = "bug",      desc = "Bug" },
	{ key = "e", type = "example",  desc = "Example" },
	{ key = "Q", type = "quote",    desc = "Quote" },
}

---Return whether the given buffer is safe to modify.
---@param bufnr integer
---@return boolean
local function is_buffer_writable(bufnr)
	return vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].modifiable and not vim.bo[bufnr].readonly
end

---Validate that `callout_type` is one of the registered Obsidian callout types.
---@param callout_type string
---@return boolean
local function is_valid_callout_type(callout_type)
	for _, callout in ipairs(obsidian_callouts) do
		if callout.type == callout_type then
			return true
		end
	end
	return false
end

---Insert an Obsidian-style callout block below the current line and position
---the cursor at the end of the body line in insert mode. The user can edit
---the title by escaping to normal mode and pressing `kA`.
---@param callout_type string Callout type identifier (e.g. "note", "warning").
local function insert_obsidian_callout(callout_type)
	local bufnr = vim.api.nvim_get_current_buf()
	if not is_buffer_writable(bufnr) then
		return
	end

	local row = vim.api.nvim_win_get_cursor(0)[1]
	local header = "> [!" .. callout_type .. "] "
	local body = "> "
	vim.api.nvim_buf_set_lines(bufnr, row, row, false, { header, body })

	vim.api.nvim_win_set_cursor(0, { row + 2, #body })
	vim.cmd("startinsert!")
end

---Wrap a line range inside an Obsidian-style callout block.
---
---Modal-editing notes:
--- - This function is invoked from a user command bound to a `:`-style RHS in
---   visual mode. Pressing `:` in visual mode auto-inserts `'<,'>` as the
---   range, exits visual mode for cmdline, then returns to normal mode after
---   `<CR>`. The range arrives here as `line1` / `line2`, fully resolved by
---   Vim, so we never need to inspect visual marks or call `feedkeys`.
--- - V-line and V-block both reduce to a contiguous line range when consumed
---   as a `:` command range, which is the correct shape for a blockquote
---   callout (whole-line wrap).
---@param callout_type string Callout type identifier (e.g. "note", "warning").
---@param line1 integer 1-indexed first line of the range (inclusive).
---@param line2 integer 1-indexed last line of the range (inclusive).
local function wrap_obsidian_callout_range(callout_type, line1, line2)
	local bufnr = vim.api.nvim_get_current_buf()
	if not is_buffer_writable(bufnr) then
		return
	end
	if not is_valid_callout_type(callout_type) then
		vim.notify("Unknown Obsidian callout type: " .. tostring(callout_type), vim.log.levels.ERROR)
		return
	end
	if line1 < 1 or line2 < line1 then
		vim.notify("Invalid range for Obsidian callout wrap", vim.log.levels.WARN)
		return
	end

	local lines = vim.api.nvim_buf_get_lines(bufnr, line1 - 1, line2, false)
	local header = "> [!" .. callout_type .. "] "
	local wrapped = { header }
	for _, line in ipairs(lines) do
		table.insert(wrapped, "> " .. line)
	end
	vim.api.nvim_buf_set_lines(bufnr, line1 - 1, line2, false, wrapped)

	-- Land at the end of the header so the user can append a title with `a`
	-- or `A`, keeping the operation discoverable via normal-mode motions.
	vim.api.nvim_win_set_cursor(0, { line1, #header })
end

vim.api.nvim_create_user_command("ObsidianCalloutWrap", function(opts)
	wrap_obsidian_callout_range(opts.fargs[1], opts.line1, opts.line2)
end, {
	range = true,
	nargs = 1,
	complete = function()
		local names = {}
		for _, callout in ipairs(obsidian_callouts) do
			table.insert(names, callout.type)
		end
		return names
	end,
	desc = "Wrap range inside an Obsidian callout block",
})

for _, callout in ipairs(obsidian_callouts) do
	local lhs = "<leader>O!" .. callout.key
	map("n", lhs, function()
		insert_obsidian_callout(callout.type)
	end, { desc = "Callout: " .. callout.desc })

	-- Use a `:`-style RHS so Vim performs the standard visual→cmdline→normal
	-- modal transition. The `'<,'>` range is auto-inserted by `:` in visual
	-- mode and consumed by `:ObsidianCalloutWrap`, which the user command
	-- declares via `range = true`. This avoids `<Cmd>`/`feedkeys` workarounds.
	map("x", lhs,
		string.format(":ObsidianCalloutWrap %s<CR>", callout.type),
		{ silent = true, desc = "Wrap selection in " .. callout.desc .. " callout" })
end

-- Enhanced plugin manager keybindings
local function call_plugin_manager(func_name)
	local ok, PluginManager = pcall(require, "core.plugin-manager")
	if ok then
		PluginManager[func_name](PluginManager)
	else
		vim.notify("Plugin Manager not available", vim.log.levels.WARN)
	end
end

map("n", "<leader>CUa", function()
	call_plugin_manager("update_all_plugins")
end, { desc = "Update All Plugins" })
map("n", "<leader>CUs", function()
	call_plugin_manager("show_status")
end, { desc = "Plugin Status" })
map("n", "<leader>CUc", function()
	call_plugin_manager("cleanup_orphaned")
end, { desc = "Cleanup Orphaned Plugins" })

return {}

