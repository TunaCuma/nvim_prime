local root_files = {
	".luarc.json",
	".luarc.jsonc",
	".luacheckrc",
	".stylua.toml",
	"stylua.toml",
	"selene.toml",
	"selene.yml",
	".git",
}

local function get_python_path()
	-- Use activated virtualenv.
	if vim.env.VIRTUAL_ENV then
		return require("lspconfig.util").path.join(vim.env.VIRTUAL_ENV, "bin", "python")
	end

	-- Fallback to system Python.
	return vim.fn.exepath("python3") or vim.fn.exepath("python") or "python"
end

local function setup_lsp(server_name, config)
	config = config or {}

	if vim.fn.has("nvim-0.11") == 1 then
		vim.lsp.config(server_name, config)
		vim.lsp.enable(server_name)
		return
	end

	require("lspconfig")[server_name].setup(config)
end

local function has_executable(bin)
	return vim.fn.executable(bin) == 1
end

return {
	"neovim/nvim-lspconfig",
	dependencies = {
		"stevearc/conform.nvim",
		"williamboman/mason.nvim",
		"williamboman/mason-lspconfig.nvim",
		"hrsh7th/cmp-nvim-lsp",
		"hrsh7th/cmp-buffer",
		"hrsh7th/cmp-path",
		"hrsh7th/cmp-cmdline",
		"hrsh7th/nvim-cmp",
		"L3MON4D3/LuaSnip",
		"saadparwaiz1/cmp_luasnip",
		"j-hui/fidget.nvim",
	},

	config = function()
		require("conform").setup({
			formatters_by_ft = {},
		})
		local cmp = require("cmp")
		local cmp_lsp = require("cmp_nvim_lsp")
		local capabilities = vim.tbl_deep_extend(
			"force",
			{},
			vim.lsp.protocol.make_client_capabilities(),
			cmp_lsp.default_capabilities()
		)

		require("fidget").setup({})
		require("mason").setup()
		local lsp_ensure_installed = {
			"lua_ls",
			"rust_analyzer",
			"basedpyright",
			"ruff",
			"ts_ls",
			"eslint",
			"clangd",
			"kotlin_language_server",
		}
		if has_executable("go") then
			table.insert(lsp_ensure_installed, "gopls")
		end
		require("mason-lspconfig").setup({
			ensure_installed = lsp_ensure_installed,
			handlers = {
				function(server_name) -- default handler (optional)
					setup_lsp(server_name, {
						capabilities = capabilities,
					})
				end,

				["clangd"] = function()
					-- Default adds `proto`; protols owns protobuf buffers — avoids duplicate diagnostics.
					setup_lsp("clangd", {
						capabilities = capabilities,
						filetypes = { "c", "cpp", "objc", "objcpp", "cuda" },
					})
				end,

				zls = function()
					local lspconfig = require("lspconfig")
					setup_lsp("zls", {
						root_dir = lspconfig.util.root_pattern(".git", "build.zig", "zls.json"),
						settings = {
							zls = {
								enable_inlay_hints = true,
								enable_snippets = true,
								warn_style = true,
							},
						},
					})
					vim.g.zig_fmt_parse_errors = 0
					vim.g.zig_fmt_autosave = 0
				end,
				["lua_ls"] = function()
					setup_lsp("lua_ls", {
						capabilities = capabilities,
						on_init = function(client)
							local path = client.workspace_folders[1].name
							if
								vim.loop.fs_stat(path .. "/.luarc.json") or vim.loop.fs_stat(path .. "/.luarc.jsonc")
							then
								return
							end

							client.config.settings.Lua = vim.tbl_deep_extend("force", client.config.settings.Lua, {
								runtime = {
									-- Tell the language server which version of Lua you're using
									-- (most likely LuaJIT in the case of Neovim)
									version = "LuaJIT",
								},
								-- Make the server aware of Neovim runtime files
								workspace = {
									checkThirdParty = false,
									library = {
										vim.env.VIMRUNTIME,
										-- Depending on the usage, you might want to add additional paths here.
										-- "${3rd}/luv/library"
										-- "${3rd}/busted/library",
									},
									-- or pull in all of 'runtimepath'. NOTE: this is a lot slower
									-- library = vim.api.nvim_get_runtime_file("", true)
								},
							})
						end,
						settings = {
							Lua = {
								format = {
									enable = true,
									-- Put format options here
									-- NOTE: the value should be STRING!!
									defaultConfig = {
										indent_style = "space",
										indent_size = "2",
									},
								},
							},
						},
					})
				end,
				["basedpyright"] = function()
					setup_lsp("basedpyright", {
						capabilities = capabilities,
						on_attach = function(client, bufnr)
							-- Disable document formatting (use ruff for that)
							client.server_capabilities.document_formatting = false
							-- Disable semantic tokens if you prefer treesitter highlighting
							client.server_capabilities.semanticTokensProvider = nil

							-- Enable inlay hints if supported (Neovim 0.10+)
							if client.supports_method("textDocument/inlayHint") then
								vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
							end
						end,
						settings = {
							basedpyright = {
								analysis = {
									autoSearchPaths = true,
									diagnosticMode = "openFilesOnly", -- Only check open files for better performance
									useLibraryCodeForTypes = true,
									typeCheckingMode = "basic", -- Change to "all" if you want stricter checking
									-- Disable noisy diagnostics, especially for Django
									diagnosticSeverityOverrides = {
										reportAny = false,
										reportMissingTypeArgument = false,
										reportMissingTypeStubs = false,
										reportUnknownArgumentType = false,
										reportUnknownMemberType = false,
										reportUnknownParameterType = false,
										reportUnknownVariableType = false,
										reportUnusedCallResult = false,
										reportAttributeAccessIssue = false,
										reportCallIssue = false,
										reportArgumentType = false,
										reportAssignmentType = false,
										reportGeneralTypeIssues = false,
										reportOptionalSubscript = false,
										reportOptionalMemberAccess = false,
										reportOptionalCall = false,
										reportOptionalIterable = false,
										reportOptionalContextManager = false,
										reportOptionalOperand = false,
										reportIncompatibleMethodOverride = false,
										reportIncompatibleVariableOverride = false,
										reportUntypedFunctionDecorator = false,
										reportUntypedClassDecorator = false,
										reportUntypedBaseClass = false,
										reportUntypedNamedTuple = false,
									},
								},
							},
							python = {},
						},
						before_init = function(_, config)
							local python_path = get_python_path()
							config.settings.python.pythonPath = python_path
							-- Optional: notify which Python path is being used
							-- vim.notify("Using Python: " .. python_path)
						end,
					})
				end,

			["ruff"] = function()
				setup_lsp("ruff", {
					capabilities = capabilities,
				})
			end,

			-- kotlin-language-server parses initializationOptions with Gson as an object.
			-- Empty Lua tables encode as JSON [] (see :h vim.json.encode), which crashes the server.
			-- Default nvim-lspconfig also sets storagePath when the config module loads, not per workspace.
			-- KLS keeps a symbol cache in kls_database.db; it can lag behind refactors. Use
			-- :KotlinLspReindex to delete that file and restart the server (replaces manual rm + LspRestart).
			["kotlin_language_server"] = function()
				local lspconfig = require("lspconfig")
				local kls_root = lspconfig.util.root_pattern(
					"settings.gradle",
					"settings.gradle.kts",
					"build.xml",
					"pom.xml",
					"build.gradle",
					"build.gradle.kts"
				)

				--- Best-effort JVM target for kotlin-language-server (matches Gradle when possible).
				--- Remote-only version catalogs (e.g. Udemy stencil) have no local literal — use gradle.properties
				--- kotlin.jvm.target=N or rely on fallback (17 = common modern default).
				local function kls_read_file(path)
					local f = io.open(path, "r")
					if not f then
						return nil
					end
					local s = f:read("*a")
					f:close()
					return s
				end

				local function infer_kotlin_jvm_target(root_dir)
					if not root_dir or root_dir == "" then
						return "17"
					end

					local text = kls_read_file(vim.fs.joinpath(root_dir, "gradle.properties"))
					if text then
						for _, line in ipairs(vim.split(text, "\n")) do
							local v = line:match("^%s*kotlin%.jvm%.target%s*=%s*(%S+)")
							if v then
								return v
							end
						end
					end

					text = kls_read_file(vim.fs.joinpath(root_dir, "gradle", "libs.versions.toml"))
					if text then
						local in_versions = false
						for _, line in ipairs(vim.split(text, "\n")) do
							if line:match("^%s*%[versions%]%s*$") then
								in_versions = true
							elseif line:match("^%s*%[") then
								in_versions = false
							elseif in_versions then
								local v = line:match('^%s*jvm%s*=%s*["\']([%d%.]+)["\']')
									or line:match("^%s*jvm%s*=%s*(%d+)%s*$")
								if v then
									return v
								end
							end
						end
					end

					for _, name in ipairs({ "build.gradle.kts", "build.gradle" }) do
						text = kls_read_file(vim.fs.joinpath(root_dir, name))
						if text then
							local t = text:match("jvmToolchain%s*%(%s*(%d+)%s*%)")
								or text:match("jvmToolchain%s*%{[^}]*languageVersion%s*=%s*JavaLanguageVersion%.of%((%d+)%)")
								or text:match("JavaVersion%.VERSION_(%d+)")
								or text:match('JvmTarget%.fromTarget%(%s*["\']([%d%.]+)["\']%s*%)')
								or text:match("JvmTarget%.JVM_(%d+)")
								or text:match('jvmTarget%s*[=:]%s*["\']([%d%.]+)["\']')
								or text:match('jvmTarget%.set%(%s*["\']([%d%.]+)["\']')
							if t then
								return t
							end
						end
					end

					text = kls_read_file(vim.fs.joinpath(root_dir, "pom.xml"))
					if text then
						local t = text:match("<kotlin%.compiler%.jvmTarget>([^<]+)</kotlin%.compiler%.jvmTarget>")
						if t then
							return vim.trim(t)
						end
					end

					text = kls_read_file(vim.fs.joinpath(root_dir, ".java-version"))
					if text then
						local t = vim.trim((text:gsub("\n.*", "")))
						if t ~= "" then
							return t
						end
					end

					return "17"
				end

				local function kotlin_lsp_workspace_root()
					for _, c in ipairs(vim.lsp.get_clients({ name = "kotlin_language_server" })) do
						if c.config.root_dir then
							return c.config.root_dir
						end
						if c.workspace_folders and c.workspace_folders[1] then
							return vim.uri_to_fname(c.workspace_folders[1].uri)
						end
					end
					return kls_root(vim.api.nvim_buf_get_name(0))
				end

				vim.api.nvim_create_user_command("KotlinLspReindex", function()
					local root = kotlin_lsp_workspace_root()
					if not root or root == "" then
						vim.notify("Kotlin LSP: no workspace root (open a .kt file in a Gradle/Maven project)", vim.log.levels.WARN)
						return
					end
					local db = vim.fs.joinpath(root, "kls_database.db")
					if vim.fn.filereadable(db) == 1 then
						local ok, err = os.remove(db)
						if not ok then
							vim.notify("Kotlin LSP: could not remove " .. db .. (err and (": " .. err) or ""), vim.log.levels.WARN)
							return
						end
						vim.notify("Kotlin LSP: removed " .. db, vim.log.levels.INFO)
					else
						vim.notify("Kotlin LSP: no cache at " .. db .. " (restarting)", vim.log.levels.INFO)
					end
					pcall(vim.cmd, "LspRestart kotlin_language_server")
				end, { desc = "Remove kls_database.db and restart kotlin_language_server" })

				setup_lsp("kotlin_language_server", {
					capabilities = capabilities,
					on_new_config = function(new_config, root_dir)
						if root_dir and root_dir ~= "" then
							new_config.init_options = { storagePath = root_dir }
						else
							new_config.init_options = vim.empty_dict()
						end
						local jvm_target = infer_kotlin_jvm_target(root_dir)
						new_config.settings = vim.tbl_deep_extend("force", new_config.settings or {}, {
							kotlin = {
								compiler = {
									jvm = { target = jvm_target },
								},
							},
						})
					end,
				})
			end,

		},
	})

		-- kulala-ls: npm i -g @mistweaverco/kulala-ls (not on Mason)
		setup_lsp("kulala_ls", {
			capabilities = capabilities,
			filetypes = { "http", "rest" },
			root_dir = function(fname)
				local git = vim.fs.find(".git", { path = fname, upward = true })[1]
				return git and vim.fs.dirname(git) or vim.fs.dirname(fname)
			end,
		})

		-- protols: protobuf without buf.yaml (install: :MasonInstall protols). Buf's buf_ls expects buf modules.
		local function protols_root(fname)
			local git_marker = vim.fs.find(".git", { path = fname, upward = true })[1]
			if not git_marker then
				return vim.fs.dirname(fname)
			end
			local repo = vim.fs.dirname(git_marker)
			local protos = vim.fs.joinpath(repo, "protos")
			if vim.fn.isdirectory(protos) == 1 then
				return protos
			end
			return repo
		end

		setup_lsp("protols", {
			capabilities = capabilities,
			single_file_support = true,
			root_dir = protols_root,
		})

		local cmp_select = { behavior = cmp.SelectBehavior.Select }

		cmp.setup({
			snippet = {
				expand = function(args)
					require("luasnip").lsp_expand(args.body) -- For `luasnip` users.
				end,
			},
			mapping = cmp.mapping.preset.insert({
				["<C-p>"] = cmp.mapping.select_prev_item(cmp_select),
				["<C-n>"] = cmp.mapping.select_next_item(cmp_select),
				["<CR>"] = cmp.mapping.confirm({ select = true }),
				["<Esc>"] = cmp.mapping.abort(),
				["<C-Space>"] = cmp.mapping.complete(),
			}),
			enabled = function()
				local buftype = vim.api.nvim_buf_get_option(0, "buftype")
				-- disable cmp in certain buffer or filetypes
				if buftype == "prompt" then
					return false
				end
				return true
			end,
			sources = cmp.config.sources({
				{ name = "copilot", group_index = 2 },
				{ name = "nvim_lsp" },
				{ name = "luasnip" }, -- For luasnip users.
			}, {
				{ name = "buffer" },
			}),
		})

		-- Configure sources specifically for markdown files (no buffer suggestions)
		cmp.setup.filetype("markdown", {
			sources = cmp.config.sources({
				{ name = "copilot", group_index = 2 },
				{ name = "luasnip" }, -- For luasnip users (your snippets)
				{ name = "path" }, -- File path completion
			}),
		})

		vim.diagnostic.config({
			-- update_in_insert = true,
			float = {
				focusable = false,
				style = "minimal",
				border = "rounded",
				source = "always",
				header = "",
				prefix = "",
			},
		})
	end,
}
