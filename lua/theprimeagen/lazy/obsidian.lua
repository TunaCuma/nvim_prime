local vault = vim.fn.expand("~/Desktop/obsidian-vault")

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
		vim.api.nvim_put({ "", "## [title] — " .. date, "- Who it affects:", "- Workaround:", "- Potential fix:", "- Status: open" }, "l", true, true)
		vim.fn.search("%[title%]", "b")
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
		-- ── Search / navigate ──
		{
			"<leader>of",
			function()
				require("telescope.builtin").find_files({
					cwd = vault .. "/work/meeting-notes",
					prompt_title = "Meeting Notes",
				})
			end,
			desc = "Find meeting notes",
		},
		{
			"<leader>og",
			function()
				require("telescope.builtin").live_grep({
					cwd = vault .. "/work",
					prompt_title = "Grep work notes",
				})
			end,
			desc = "Grep work notes",
		},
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
