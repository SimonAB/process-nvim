-- Pandoc Lua filter: turns CMTSTART<id>END ... CMTSTOP<id>END tokens emitted by
-- typst-docx-prep.py into native Microsoft Word margin comments (OOXML comments.xml).

local comments_by_id = {}

local function load_comments(path)
	if not path or path == "" then
		return
	end
	local f = io.open(path, "r")
	if not f then
		return
	end
	local content = f:read("*a")
	f:close()
	local ok, decoded = pcall(pandoc.json.decode, content)
	if ok and type(decoded) == "table" then
		for _, item in ipairs(decoded) do
			comments_by_id[tostring(item.id)] = item
		end
	end
end

load_comments(os.getenv("TYPST_DOCX_COMMENTS_JSON"))

local function split_tokens(inlines)
	local out = pandoc.List()
	local timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ")

	for _, el in ipairs(inlines) do
		if el.t == "Str" then
			local s = el.text
			local i = 1
			local matched_any = false
			while i <= #s do
				local s1, e1, id1 = s:find("CMTSTART(%d+)END", i)
				local s2, e2, id2 = s:find("CMTSTOP(%d+)END", i)

				local kind, ms, me, cid
				if s1 and (not s2 or s1 < s2) then
					kind, ms, me, cid = "start", s1, e1, id1
				elseif s2 then
					kind, ms, me, cid = "stop", s2, e2, id2
				end

				if not kind then
					if matched_any then
						local rest = s:sub(i)
						if rest ~= "" then
							out:insert(pandoc.Str(rest))
						end
					end
					break
				end

				matched_any = true
				if ms > i then
					out:insert(pandoc.Str(s:sub(i, ms - 1)))
				end

				if kind == "start" then
					local info = comments_by_id[cid] or { tag = "TODO", text = "TODO" }
					out:insert(pandoc.Span(
						{ pandoc.Str(info.text) },
						pandoc.Attr("", { "comment-start" }, {
							id = cid,
							author = info.tag,
							date = timestamp,
						})
					))
				else
					out:insert(pandoc.Span(
						{},
						pandoc.Attr("", { "comment-end" }, { id = cid })
					))
				end
				i = me + 1
			end

			if not matched_any then
				out:insert(el)
			end
		else
			out:insert(el)
		end
	end

	return out
end

function Inlines(inlines)
	return split_tokens(inlines)
end
