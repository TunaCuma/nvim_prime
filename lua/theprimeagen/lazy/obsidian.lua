local vault = vim.fn.expand("~/Desktop/obsidian-vault")
--- Jira sprint snapshot (`uv run main.py` JSON). Override if your repo lives elsewhere.
local sprint_script_dir = vim.fn.expand("~/Code/atlassian-playground")

local function ensure_dir(filepath)
	vim.fn.mkdir(vim.fn.fnamemodify(filepath, ":h"), "p")
end

local function monday_of_week()
	local t = os.time()
	local wday = os.date("*t", t).wday -- 1=Sun, 2=Mon
	local offset = (wday - 2) % 7
	return os.date("%Y-%m-%d", t - offset * 86400)
end

local function read_template(name)
	local path = vault .. "/Templates/" .. name .. ".md"
	if vim.fn.filereadable(path) == 0 then
		return nil
	end
	local lines = vim.fn.readfile(path)
	local date = os.date("%Y-%m-%d")
	for i, line in ipairs(lines) do
		lines[i] = line:gsub("{{date[^}]*}}", date):gsub("{{time[^}]*}}", os.date("%H:%M"))
	end
	return lines
end

local function open_or_create(filepath, lines)
	ensure_dir(filepath)
	local exists = vim.fn.filereadable(filepath) == 1
	if not exists and lines then
		vim.fn.writefile(lines, filepath)
	end
	vim.cmd("edit " .. vim.fn.fnameescape(filepath))
	return exists
end

--- Jira wiki / description → readable Markdown-ish lines (pipe links, bullets, *Heading* lines).
local function jira_pipe_links_to_md(s)
	if not s or s == "" then
		return s
	end
	-- `[label|url|smart-link]` (Confluence/Jira smart links)
	s = s:gsub("%[([^%[%]]+)%|([^%[%]]+)%|smart%-link%]", "[%1](%2)")
	local prev
	repeat
		prev = s
		s = s:gsub("%[([^%[%]|%c]+)%|([^%[%]|%c]+)%]", "[%1](%2)")
	until s == prev
	return s
end

local function jira_strip_panels(s)
	if not s then
		return s
	end
	s = s:gsub("{panel[^}]*}", "\n")
	s = s:gsub("{panel}", "\n")
	return s
end

local function jira_description_to_lines(description)
	if not description or description == "" then
		return {}
	end
	local text = jira_strip_panels(jira_pipe_links_to_md(description))
	local out = {}
	for line in (text .. "\n"):gmatch("([^\r\n]*)\n") do
		local trimmed = line:gsub("%s+$", "")
		if trimmed:match("^%*%s+%S") then
			trimmed = trimmed:gsub("^%*%s+", "- ")
		elseif trimmed:match("^%*[^%*]+%*$") then
			trimmed = "### " .. trimmed:gsub("^%*", ""):gsub("%*$", "")
		end
		out[#out + 1] = trimmed
	end
	return out
end

local function fetch_jira_sprint_json()
	local dir = vim.fn.fnameescape(sprint_script_dir)
	local out = vim.fn.system("cd " .. dir .. " && uv run main.py")
	if vim.v.shell_error ~= 0 then
		return nil, (out ~= "" and out or "uv run main.py exited " .. vim.v.shell_error)
	end
	local ok, data = pcall(vim.json.decode, out)
	if not ok then
		return nil, "JSON decode failed: " .. tostring(data)
	end
	return data, nil
end

--- "In Code Review", "Under review", etc. Substring `review` on normalized status. Excludes exact `reviewed` (often a done-like column).
local function status_is_review_stage(s)
	if s == "reviewed" then
		return false
	end
	return s:find("review", 1, true) ~= nil
end

--- Jira status → checkbox body: ` `, `~`, `!`, `>`, `x` (To Be Released, In Review, and any status containing `review` use `>`).
local function status_checkbox_symbol(status)
	local s = (status or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
	if s == "to do" or s == "todo" then
		return " "
	elseif s == "in progress" then
		return "~"
	elseif s == "blocked" then
		return "!"
	elseif s == "done" or s == "reviewed" then
		return "x"
	elseif s == "in review" or s == "to be released" or status_is_review_stage(s) then
		return ">"
	end
	return " "
end

--- Lower sort rank = higher in file. To Do first, Done last.
local function status_sort_rank(status)
	local s = (status or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
	if s == "to do" or s == "todo" then
		return 10
	elseif s == "blocked" then
		return 20
	elseif s == "in progress" then
		return 30
	elseif s == "done" or s == "reviewed" then
		return 90
	elseif s == "in review" or s == "to be released" or status_is_review_stage(s) then
		return 40
	end
	return 50
end

local function sprint_issues_sorted(issues)
	local sorted = {}
	for i, iss in ipairs(issues) do
		sorted[i] = iss
	end
	table.sort(sorted, function(a, b)
		local ra, rb = status_sort_rank(a.status), status_sort_rank(b.status)
		if ra ~= rb then
			return ra < rb
		end
		return (a.key or "") < (b.key or "")
	end)
	return sorted
end

local function fence_for_body(body)
	local max_run, run = 0, 0
	for i = 1, #body do
		if body:sub(i, i) == "`" then
			run = run + 1
			max_run = math.max(max_run, run)
		else
			run = 0
		end
	end
	return string.rep("`", math.max(3, max_run + 1))
end

local function append_description_fenced(lines, description)
	local desc_lines = jira_description_to_lines(description)
	local body = table.concat(desc_lines, "\n")
	if body == "" then
		lines[#lines + 1] = "_No description._"
		return
	end
	local fence = fence_for_body(body)
	lines[#lines + 1] = "**Description**"
	lines[#lines + 1] = ""
	lines[#lines + 1] = fence .. "text"
	vim.list_extend(lines, desc_lines)
	lines[#lines + 1] = fence
end

--- Marker folds use `foldmarker` (see `open_sprint_note_from_jira`). Default `{{{,}}}` breaks on `}}}` in Jira text; we use a rare prefix/suffix instead.
local SPRINT_FOLD_START = "OBSFOLD{{{"
local SPRINT_FOLD_END = "}}}OBSFOLD"
local SPRINT_FOLD_MARKER_OPT = "OBSFOLD{{{,}}}OBSFOLD"

--- Preserve text between `<!-- TUNA_NOTES:KEY -->` … `<!-- /TUNA_NOTES:KEY -->` across regenerations.
local function parse_tuna_notes(path)
	local map = {}
	if vim.fn.filereadable(path) ~= 1 then
		return map
	end
	local lines = vim.fn.readfile(path)
	local cur_key, acc = nil, {}
	local function flush()
		if cur_key then
			map[cur_key] = table.concat(acc, "\n")
			cur_key, acc = nil, {}
		end
	end
	for _, line in ipairs(lines) do
		local ks = line:match("^<!%-%-%s*TUNA_NOTES:([%w%-]+)%s*%-%->%s*$")
		local ke = line:match("^<!%-%-%s*/TUNA_NOTES:([%w%-]+)%s*%-%->%s*$")
		if ks then
			flush()
			cur_key = ks
			acc = {}
		elseif ke then
			if cur_key == ke then
				map[cur_key] = table.concat(acc, "\n")
				cur_key, acc = nil, {}
			end
		elseif cur_key then
			acc[#acc + 1] = line
		end
	end
	flush()
	return map
end

local function append_tuna_notes_section(lines, key, preserved)
	lines[#lines + 1] = "#### Tuna's notes"
	lines[#lines + 1] = ""
	lines[#lines + 1] = "<!-- TUNA_NOTES:" .. key .. " -->"
	local saved = preserved[key]
	if saved and saved ~= "" then
		for bl in (saved .. "\n"):gmatch("([^\n]*)\n") do
			lines[#lines + 1] = bl
		end
	else
		lines[#lines + 1] = ""
	end
	lines[#lines + 1] = "<!-- /TUNA_NOTES:" .. key .. " -->"
end

local function append_issue_block(lines, issue, preserved)
	local key = issue.key or "?"
	local summary = (issue.summary or "(no summary)"):gsub("\n", " ")
	local sym = status_checkbox_symbol(issue.status)
	lines[#lines + 1] = "- [" .. sym .. "] [[" .. key .. "]] " .. summary
	lines[#lines + 1] = SPRINT_FOLD_START
	lines[#lines + 1] = ""
	lines[#lines + 1] = "**Assignee:** " .. tostring(issue.assignee or "—")
	lines[#lines + 1] = "**Status:** " .. tostring(issue.status or "—")
	lines[#lines + 1] = ""
	append_description_fenced(lines, issue.description)
	lines[#lines + 1] = ""
	append_tuna_notes_section(lines, key, preserved)
	lines[#lines + 1] = ""
	lines[#lines + 1] = SPRINT_FOLD_END
	lines[#lines + 1] = ""
end

local function append_sprint_block(lines, heading, sprint, preserved)
	lines[#lines + 1] = "## " .. heading
	lines[#lines + 1] = ""
	if not sprint or type(sprint) ~= "table" or next(sprint) == nil then
		lines[#lines + 1] = "_No sprint data._"
		lines[#lines + 1] = ""
		return
	end
	lines[#lines + 1] = "- **Name:** " .. tostring(sprint.name or "—")
	lines[#lines + 1] = "- **State:** " .. tostring(sprint.state or "—")
	lines[#lines + 1] = "- **Goal:** " .. tostring(sprint.goal or "—")
	lines[#lines + 1] = "- **Start:** "
		.. tostring(sprint.startDate or "—")
		.. " → **End:** "
		.. tostring(sprint.endDate or "—")
	if sprint.completeDate then
		lines[#lines + 1] = "- **Complete:** " .. tostring(sprint.completeDate)
	end
	lines[#lines + 1] = ""
	local issues = sprint.issues
	if type(issues) ~= "table" or #issues == 0 then
		lines[#lines + 1] = "_No issues in this sprint._"
		lines[#lines + 1] = ""
		return
	end
	local sorted = sprint_issues_sorted(issues)
	lines[#lines + 1] = "### Issues (" .. #sorted .. ")"
	lines[#lines + 1] = ""
	for _, issue in ipairs(sorted) do
		append_issue_block(lines, issue, preserved)
	end
end

local function build_sprint_note_lines(data, date, preserved)
	local lines = {
		"# Sprint snapshot — " .. date,
		"",
		"_From Jira (`uv run main.py`). Lines `- [ ] [[KEY]]` use status boxes; **`<!-- TUNA_NOTES:KEY -->`** blocks are kept when you refresh (`<leader>oS` / `<leader>ou`)._",
		"",
	}
	append_sprint_block(lines, "Current sprint", data.currentSprint, preserved)
	append_sprint_block(lines, "Grooming sprint", data.groomingSprint, preserved)
	append_sprint_block(lines, "Next sprint", data.nextSprint, preserved)
	return lines
end

--- Fetches Jira JSON, writes `work/meeting-notes/sprints/<date>-sprint.md`, merges Tuna's notes if file exists, opens with folds closed.
local function open_sprint_note_from_jira()
	local date = os.date("%Y-%m-%d")
	local filepath = vault .. "/work/meeting-notes/sprints/" .. date .. "-sprint.md"
	local data, err = fetch_jira_sprint_json()
	if not data then
		vim.notify("[sprint] " .. (err or "unknown error"), vim.log.levels.ERROR)
		return
	end
	local preserved = parse_tuna_notes(filepath)
	local note_lines = build_sprint_note_lines(data, date, preserved)
	ensure_dir(filepath)
	vim.fn.writefile(note_lines, filepath)
	vim.cmd("edit " .. vim.fn.fnameescape(filepath))
	vim.schedule(function()
		vim.opt_local.foldmarker = SPRINT_FOLD_MARKER_OPT
		vim.opt_local.foldmethod = "marker"
		vim.opt_local.foldenable = true
		pcall(vim.cmd, "normal! zM")
	end)
end

local function worknote(choice)
	local date = os.date("%Y-%m-%d")

	if choice == "standup" then
		local monday = monday_of_week()
		local filepath = vault .. "/work/meeting-notes/standups/" .. monday .. "-standup-week.md"
		local today = os.date("%a") -- Mon, Tue, etc.
		open_or_create(filepath, {
			"# Standup Week — " .. monday,
			"",
			"## Mon",
			"- ",
			"",
			"## Tue",
			"- ",
			"",
			"## Wed",
			"- ",
			"",
			"## Thu",
			"- ",
			"",
			"## Fri",
			"- ",
			"",
			"---",
			"",
			"## Pain points spotted this week",
			"- ",
			"",
			"## Someone I could help unblock",
			"- ",
		})
		vim.fn.search("## " .. today, "w")
		vim.cmd("normal! j$")
	elseif choice == "1on1" then
		local filepath = vault .. "/work/meeting-notes/cansu/" .. date .. "-1on1.md"
		local tmpl = read_template("1on1")
		open_or_create(filepath, tmpl)
	elseif choice == "tech-discussion" then
		local filepath = vault .. "/work/meeting-notes/tech-discussions/" .. date .. "-tech-discussion.md"
		local tmpl = read_template("tech-discussion")
		open_or_create(filepath, tmpl)
	elseif choice == "learning" then
		local filepath = vault .. "/work/meeting-notes/learning-sessions/" .. date .. "-learning.md"
		local tmpl = read_template("learning-session")
		open_or_create(filepath, tmpl)
	elseif choice == "retro" then
		local filepath = vault .. "/work/meeting-notes/retros/" .. date .. "-retro.md"
		local tmpl = read_template("retro")
		open_or_create(filepath, tmpl)
	elseif choice == "incident" then
		local filepath = vault .. "/work/incidents/" .. date .. "-incident.md"
		local tmpl = read_template("incident")
		open_or_create(filepath, tmpl)
	elseif choice == "til" then
		local filepath = vault .. "/work/til/" .. date .. "-til.md"
		local tmpl = read_template("til")
		open_or_create(filepath, tmpl)
	elseif choice == "brag" then
		local filepath = vault .. "/work/performance-review/brag-2026.md"
		open_or_create(filepath, nil)
		vim.cmd("normal! Go")
		vim.api.nvim_put({ "- [" .. date .. "] " }, "c", true, true)
		vim.cmd("startinsert!")
		return
	elseif choice == "pain-point" then
		local filepath = vault .. "/work/team/pain-points.md"
		open_or_create(filepath, nil)
		vim.cmd("normal! Go")
		vim.api.nvim_put(
			{
				"",
				"## [title] — " .. date,
				"- Who it affects:",
				"- Workaround:",
				"- Potential fix:",
				"- Status: open",
			},
			"l",
			true,
			true
		)
		vim.fn.search("%[title%]", "b")
		return
	elseif choice == "sprint" then
		open_sprint_note_from_jira()
		return
	end
end

return {
	"epwalsh/obsidian.nvim",
	version = "*",
	lazy = true,
	ft = "markdown",
	cmd = { "ObsidianNewFromTemplate" },
	dependencies = {
		"nvim-lua/plenary.nvim",
	},
	opts = {
		workspaces = {
			{
				name = "main",
				path = "~/Desktop/obsidian-vault",
			},
		},
		templates = {
			folder = "~/Desktop/obsidian-vault/Templates",
		},
		ui = {
			enable = false,
		},
	},
	keys = {
		-- ── Worknote keymaps ──
		{
			"<leader>ow",
			function()
				local types = {
					"standup",
					"1on1",
					"tech-discussion",
					"learning",
					"retro",
					"incident",
					"til",
					"sprint",
					"brag",
					"pain-point",
				}
				vim.ui.select(types, { prompt = "Worknote:" }, function(choice)
					if choice then
						worknote(choice)
					end
				end)
			end,
			desc = "Worknote picker",
		},
		{
			"<leader>os",
			function()
				worknote("standup")
			end,
			desc = "Worknote: standup",
		},
		{
			"<leader>o1",
			function()
				worknote("1on1")
			end,
			desc = "Worknote: 1on1",
		},
		{
			"<leader>oS",
			function()
				open_sprint_note_from_jira()
			end,
			desc = "Worknote: sprint snapshot / refresh (merge Tuna's notes)",
		},
		-- -- ── Search / navigate ──
		-- {
		-- 	"<leader>of",
		-- 	function()
		-- 		require("telescope.builtin").find_files({
		-- 			cwd = vault .. "/work/meeting-notes",
		-- 			prompt_title = "Meeting Notes",
		-- 		})
		-- 	end,
		-- 	desc = "Find meeting notes",
		-- },
		-- {
		-- 	"<leader>og",
		-- 	function()
		-- 		require("telescope.builtin").live_grep({
		-- 			cwd = vault .. "/work",
		-- 			prompt_title = "Grep work notes",
		-- 		})
		-- 	end,
		-- 	desc = "Grep work notes",
		-- },
		-- ── Quick inserts (useful during meetings) ──
		{
			"<leader>ods",
			function()
				vim.api.nvim_put({ os.date("%Y-%m-%d %H:%M") }, "c", true, true)
			end,
			desc = "Insert timestamp",
		},
		{
			"<leader>ox",
			function()
				local line = vim.api.nvim_get_current_line()
				if line:match("%- %[x%]") then
					vim.api.nvim_set_current_line((line:gsub("%- %[x%]", "- [ ]", 1)))
				elseif line:match("%- %[ %]") then
					vim.api.nvim_set_current_line((line:gsub("%- %[ %]", "- [x]", 1)))
				end
			end,
			desc = "Toggle checkbox",
		},
		-- ── Image keymaps (existing) ──
		{
			"<leader>op",
			function()
				local current_file = vim.fn.expand("%:t:r")
				local current_dir = vim.fn.expand("%:p:h:t")
				local timestamp = os.date("%Y%m%d_%H%M%S")
				local filename = string.format("%s_%s_%s", current_dir, current_file, timestamp)
				filename = filename:gsub("[%s%W]", "_"):gsub("_+", "_")
				vim.cmd("ObsidianPasteImg " .. filename .. ".png")
			end,
			desc = "Paste Obsidian image with auto-generated name",
		},
		{
			"<leader>ot",
			function()
				local current_file = vim.fn.expand("%:t:r")
				local current_dir = vim.fn.expand("%:p:h:t")
				local timestamp = os.date("%Y%m%d_%H%M%S")
				local filename = string.format("%s_%s_%s", current_dir, current_file, timestamp)
				filename = filename:gsub("[%s%W]", "_"):gsub("_+", "_")

				vim.cmd("ObsidianPasteImg " .. filename .. ".png")

				vim.defer_fn(function()
					local vault_path = vim.fn.expand("~/Desktop/obsidian-vault")
					local img_path = vault_path .. "/assets/imgs/" .. filename .. ".png"

					print("Looking for image at: " .. img_path)

					if vim.fn.filereadable(img_path) == 0 then
						print("Error: Image file not found at: " .. img_path)
						return
					end

					print("Running OCR...")
					local cmd = string.format("tesseract '%s' stdout 2>&1", img_path)
					local handle = io.popen(cmd)
					local ocr_text = handle:read("*a")
					handle:close()

					print("OCR output length: " .. #ocr_text)

					if ocr_text and #ocr_text > 0 then
						ocr_text = ocr_text:gsub("^%s+", ""):gsub("%s+$", "")
						if #ocr_text > 0 then
							print("Inserting OCR text")
							vim.cmd("normal G")
							vim.api.nvim_put({ "" }, "l", false, true)
							vim.api.nvim_put({ "**Transcribed text:**" }, "l", false, true)
							vim.api.nvim_put({ "```" }, "l", false, true)
							for line in ocr_text:gmatch("[^\r\n]+") do
								vim.api.nvim_put({ line }, "l", false, true)
							end
							vim.api.nvim_put({ "```" }, "l", false, true)
						else
							print("OCR returned empty text after cleaning")
						end
					else
						print("No OCR text generated")
					end
				end, 1000)
			end,
			desc = "Paste image with OCR transcription",
		},
		{
			"<leader>oy",
			function()
				local line = vim.api.nvim_get_current_line()
				local img_path = line:match("%[.-%]%((.-)%)")

				if not img_path then
					print("No image link found on current line")
					return
				end

				local vault_path = vim.fn.expand("~/Desktop/obsidian-vault")
				local full_path = vault_path .. "/" .. img_path
				full_path = vim.fn.fnamemodify(full_path, ":p")

				if vim.fn.filereadable(full_path) == 0 then
					print("Error: Image file not found at: " .. full_path)
					return
				end

				local cmd = string.format(
					"osascript -e 'set the clipboard to (read (POSIX file \"%s\") as «class PNGf»)'",
					full_path
				)

				local result = os.execute(cmd)
				if result == 0 then
					print("Image copied to clipboard!")
				else
					print("Error copying image to clipboard")
				end
			end,
			desc = "Copy image to clipboard",
		},
	},
}
