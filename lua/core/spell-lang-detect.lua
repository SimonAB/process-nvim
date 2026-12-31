-- Automatic British English / French spell-language detection for prose buffers.
-- Checks explicit markup declarations first (Typst, LaTeX, YAML frontmatter),
-- then falls back to stopword, elision, and diacritic scoring.

local M = {}

local PROSE_FILETYPES = {
	typst = true,
	typ = true,
	markdown = true,
	text = true,
	tex = true,
	plaintex = true,
	quarto = true,
	rmd = true,
	asciidoc = true,
	gitcommit = true,
	org = true,
	rst = true,
}

-- High-frequency function words strongly indicative of French (excluding words
-- shared with English such as "a", "en", "on", "or", "as", "car", "ton", "son").
local FR_WORDS = {
	le = true, la = true, les = true, des = true, du = true, au = true, aux = true,
	un = true, une = true, et = true, est = true, sont = true, dans = true,
	pour = true, par = true, sur = true, sous = true, avec = true, sans = true,
	pas = true, plus = true, que = true, qui = true, quoi = true, dont = true,
	mais = true, ou = true, donc = true, ni = true, ne = true, se = true,
	ce = true, cet = true, cette = true, ces = true, sa = true, ses = true,
	mon = true, ma = true, mes = true, ta = true, tes = true,
	notre = true, nos = true, votre = true, vos = true, leur = true, leurs = true,
	nous = true, vous = true, ils = true, elles = true, elle = true,
	tout = true, tous = true, toute = true, toutes = true,
	comme = true, aussi = true, bien = true, fait = true, faire = true,
	entre = true, ainsi = true, alors = true, encore = true, avant = true,
	vers = true, chez = true, ici = true, peut = true, doit = true, faut = true,
	chaque = true, autre = true, autres = true,
	celui = true, celle = true, ceux = true, celles = true, cela = true, ceci = true,
	lequel = true, laquelle = true, lesquels = true, lesquelles = true,
	auxquels = true, auxquelles = true,
	["très"] = true, ["être"] = true, ["même"] = true, ["après"] = true,
	["où"] = true, ["été"] = true, ["était"] = true, ["étaient"] = true,
	["déjà"] = true, ["voilà"] = true, ["puisqu"] = true, ["jusqu"] = true,
}

-- High-frequency function words strongly indicative of English.
local EN_WORDS = {
	the = true, ["and"] = true, of = true, to = true, ["in"] = true, is = true,
	that = true, ["for"] = true, it = true, with = true, was = true, are = true,
	be = true, this = true, from = true, by = true, ["not"] = true, but = true,
	have = true, has = true, had = true, they = true, their = true, them = true,
	which = true, were = true, been = true, would = true, could = true, should = true,
	can = true, will = true, there = true, about = true, into = true, more = true,
	than = true, when = true, what = true, who = true, where = true, all = true,
	also = true, only = true, such = true, these = true, those = true, its = true,
	our = true, your = true, his = true, her = true, she = true, we = true,
	you = true, an = true, at = true, ["do"] = true, does = true, did = true,
	["if"] = true, so = true, up = true, out = true, ["then"] = true,
	because = true, ["while"] = true, through = true, between = true, during = true,
	before = true, after = true, above = true, below = true, each = true,
	few = true, most = true, other = true, some = true, any = true, both = true,
	very = true, just = true, now = true, here = true, however = true,
	therefore = true, thus = true, although = true, since = true, ["until"] = true,
	whether = true, without = true, within = true,
}

local FR_DIACRITIC_PATTERNS = {
	"é", "è", "ê", "ë", "à", "â", "ç", "ù", "û", "ô", "î", "ï", "œ", "«", "»",
	"É", "È", "Ê", "À", "Â", "Ç", "Ù", "Ô", "Î", "Œ",
}

local FR_ELISION_PREFIXES = {
	l = true, d = true, qu = true, n = true, c = true, s = true, j = true, m = true, t = true,
}

---Map a language tag/name to a supported Vim `spelllang` (`"fr"` or `"en_gb"`).
---@param tag string|nil
---@return "fr"|"en_gb"|nil
local function normalize_lang(tag)
	if not tag or tag == "" then
		return nil
	end
	local lower = tag:lower():gsub("^%s+", ""):gsub("%s+$", "")
	if lower == "fr" or lower:match("^fr[%-%_]") or lower == "french" or lower == "francais"
		or lower == "français" or lower == "frenchb" or lower == "acadian" or lower == "canadien"
	then
		return "fr"
	end
	if lower == "en" or lower:match("^en[%-%_]") or lower == "english"
		or lower == "british" or lower == "ukenglish" or lower == "american"
	then
		return "en_gb"
	end
	return nil
end

---Check for explicit language declarations in Typst, LaTeX, or YAML frontmatter.
---@param lines string[]
---@param ft string
---@return "fr"|"en_gb"|nil
local function detect_explicit(lines, ft)
	local limit = math.min(#lines, 80)

	-- YAML frontmatter (Markdown / Quarto / Rmd / text)
	if lines[1] and lines[1]:match("^%-%-%-%s*$") then
		for i = 2, limit do
			local line = lines[i]
			if line:match("^%-%-%-%s*$") or line:match("^%.%.%.%s*$") then
				break
			end
			local val = line:match('^%s*lang%s*:%s*["\']?([%a_%-]+)')
				or line:match('^%s*language%s*:%s*["\']?([%a_%-]+)')
			local lang = normalize_lang(val)
			if lang then
				return lang
			end
		end
	end

	-- Typst: `#set text(... lang: "fr" ...)`
	if ft == "typst" or ft == "typ" then
		local head = table.concat(lines, "\n", 1, limit)
		local lang_val = head:match('#set%s+text%s*%([^)]-lang%s*:%s*"([^"]+)"')
			or head:match("lang%s*:%s*\"([%a_%-]+)\"")
		local lang = normalize_lang(lang_val)
		if lang then
			return lang
		end
	end

	-- LaTeX: babel / polyglossia
	if ft == "tex" or ft == "plaintex" then
		for i = 1, limit do
			local line = lines[i]:gsub("%%.*$", "")
			-- \usepackage[english,french]{babel} -> last language is primary
			local opts = line:match("\\usepackage%s*%[([^%]]+)%]%s*{%s*babel%s*}")
			if opts then
				local last_lang = nil
				for item in opts:gmatch("[^,]+") do
					local l = normalize_lang(item)
					if l then
						last_lang = l
					end
				end
				if last_lang then
					return last_lang
				end
			end
			local poly = line:match("\\setmainlanguage%s*{%s*([%a]+)%s*}")
				or line:match("\\selectlanguage%s*{%s*([%a]+)%s*}")
			local lang = normalize_lang(poly)
			if lang then
				return lang
			end
		end
	end

	return nil
end

---Strip markup, code, and URLs from a single line before tokenising prose.
---@param line string
---@param ft string
---@return string
local function strip_markup(line, ft)
	-- Remove URLs and inline backtick code
	line = line:gsub("https?://%S+", " ")
	line = line:gsub("`[^`]*`", " ")

	if ft == "tex" or ft == "plaintex" then
		line = line:gsub("%%.*$", "")
		line = line:gsub("\\[%a@]+%*?", " ")
	elseif ft == "typst" or ft == "typ" then
		line = line:gsub("//.*$", "")
		line = line:gsub("#[%a_][%w_%-]*", " ")
	end

	return line
end

---Detect `"fr"` or `"en_gb"` from buffer lines, or `nil` if inconclusive.
---@param lines string[]
---@param ft string
---@return "fr"|"en_gb"|nil
function M.detect_lines(lines, ft)
	local explicit = detect_explicit(lines, ft)
	if explicit then
		return explicit
	end

	local fr_score = 0
	local en_score = 0
	local diacritic_hits = 0

	local start_idx = 1
	-- Skip YAML frontmatter when scoring prose
	if lines[1] and lines[1]:match("^%-%-%-%s*$") then
		for i = 2, math.min(#lines, 80) do
			if lines[i]:match("^%-%-%-%s*$") or lines[i]:match("^%.%.%.%s*$") then
				start_idx = i + 1
				break
			end
		end
	end

	local in_code_fence = false
	local max_line = math.min(#lines, start_idx + 200)

	for i = start_idx, max_line do
		local raw = lines[i]
		if raw:match("^%s*```") or raw:match("^%s*~~~") then
			in_code_fence = not in_code_fence
		elseif not in_code_fence then
			local text = strip_markup(raw, ft)

			-- Normalise curly apostrophe (U+2019) to ASCII for elision matching
			text = text:gsub("\226\128\153", "'")

			-- Count French elisions (l', d', qu', n', c', s', j', m', t')
			for prefix in text:gmatch("%f[%a](%a+)'%a") do
				if FR_ELISION_PREFIXES[prefix:lower()] then
					fr_score = fr_score + 1.5
				end
			end

			-- Count French diacritics / guillemets (capped so loanwords don't dominate)
			if diacritic_hits < 12 then
				for _, ch in ipairs(FR_DIACRITIC_PATTERNS) do
					for _ in text:gmatch(ch) do
						diacritic_hits = diacritic_hits + 1
						if diacritic_hits >= 12 then
							break
						end
					end
					if diacritic_hits >= 12 then
						break
					end
				end
			end

			-- Tokenise words (ASCII + UTF-8 accented letters)
			for word in text:gmatch("[%a\192-\255][\128-\191%a\192-\255]*") do
				local lower = word:lower()
				if FR_WORDS[lower] then
					fr_score = fr_score + 1
				elseif EN_WORDS[lower] then
					en_score = en_score + 1
				end
			end
		end
	end

	fr_score = fr_score + (diacritic_hits * 0.5)

	if fr_score + en_score < 4 then
		return nil
	end
	if fr_score > en_score * 1.2 then
		return "fr"
	end
	if en_score > fr_score * 1.2 then
		return "en_gb"
	end
	return nil
end

---Resolve the personal spellfile path for `"fr"` or `"en_gb"`.
---@param lang "fr"|"en_gb"
---@return string
local function spellfile_for(lang)
	local config_dir = vim.fn.stdpath("config")
	if lang == "fr" then
		return config_dir .. "/private/spell/fr.utf-8.add"
	end
	return config_dir .. "/private/spell/en.utf-8.add"
end

---Set buffer-local spelllang and spellfile for `bufnr`.
---@param bufnr integer Buffer number (0 for current buffer).
---@param lang "fr"|"en_gb"
---@param opts? { manual?: boolean, enable_spell?: boolean, notify?: boolean }
function M.set_language(bufnr, lang, opts)
	opts = opts or {}
	if bufnr == 0 then
		bufnr = vim.api.nvim_get_current_buf()
	end
	if not vim.api.nvim_buf_is_valid(bufnr) then
		return
	end

	if opts.manual then
		vim.b[bufnr].spell_lang_manual = true
	end

	local target_spellfile = spellfile_for(lang)
	vim.api.nvim_buf_call(bufnr, function()
		-- Set `spelllang` BEFORE `spellfile`: if `fr.utf-8.add.spl` is loaded first
		-- while `spell` is active, Neovim caches `"fr"` with only the personal word
		-- list and skips loading the main `fr.utf-8.spl` dictionary.
		if vim.bo.spelllang ~= lang then
			vim.bo.spelllang = lang
		end
		if vim.bo.spellfile ~= target_spellfile then
			vim.bo.spellfile = target_spellfile
		end
	end)

	if opts.enable_spell then
		-- Toggle off/on in the current window to refresh spell cache immediately.
		vim.wo.spell = false
		vim.wo.spell = true
	end

	if opts.notify then
		local label = (lang == "fr") and "French" or "English (British)"
		vim.notify("Spell language: " .. label, vim.log.levels.INFO)
	end
end

---Detect and apply the spell language for a prose buffer.
---@param bufnr integer
---@param force? boolean Ignore manual override when true.
---@return "fr"|"en_gb"|nil
function M.apply(bufnr, force)
	if bufnr == 0 then
		bufnr = vim.api.nvim_get_current_buf()
	end
	if not vim.api.nvim_buf_is_valid(bufnr) or not vim.api.nvim_buf_is_loaded(bufnr) then
		return nil
	end
	if vim.bo[bufnr].buftype ~= "" then
		return nil
	end
	if not force and vim.b[bufnr].spell_lang_manual then
		return nil
	end

	local ft = vim.bo[bufnr].filetype
	if not PROSE_FILETYPES[ft] then
		return nil
	end

	local line_count = vim.api.nvim_buf_line_count(bufnr)
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, math.min(line_count, 250), false)
	local detected = M.detect_lines(lines, ft)
	if detected then
		M.set_language(bufnr, detected, { manual = false, enable_spell = false, notify = false })
	end
	return detected
end

---Register autocmds and `:SpellLangDetect` command, and backfill loaded buffers.
function M.setup()
	local group = vim.api.nvim_create_augroup("SpellLangDetect", { clear = true })

	vim.api.nvim_create_autocmd({ "BufReadPost", "FileType" }, {
		group = group,
		desc = "Auto-detect British English / French spell language for prose buffers",
		callback = function(args)
			M.apply(args.buf, false)
		end,
	})

	vim.api.nvim_create_user_command("SpellLangDetect", function()
		local bufnr = vim.api.nvim_get_current_buf()
		vim.b[bufnr].spell_lang_manual = nil
		local detected = M.apply(bufnr, true)
		if detected then
			local label = (detected == "fr") and "French" or "English (British)"
			vim.notify("Detected spell language: " .. label, vim.log.levels.INFO)
		else
			vim.notify("Could not determine language (keeping " .. vim.bo[bufnr].spelllang .. ")", vim.log.levels.INFO)
		end
	end, { desc = "Re-detect British English / French spell language for current buffer" })

	-- Backfill buffers already loaded before setup() ran.
	for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
		M.apply(bufnr, false)
	end
end

return M
