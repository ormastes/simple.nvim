local root = vim.fn.getcwd()
vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:append(root .. "/after")
vim.cmd("filetype plugin on")
vim.cmd("runtime plugin/simple.lua")

vim.cmd("edit smoke.spl")
assert(vim.bo.filetype == "simple", "Simple filetype detection")
assert(vim.bo.commentstring == "# %s", "Simple commentstring")
assert(vim.bo.iskeyword:find("!", 1, true), "bang in Simple keywords")
assert(not vim.bo.iskeyword:find("?", 1, true), "question mark remains an operator")
assert(#vim.api.nvim_get_runtime_file("queries/simple/highlights.scm", false) > 0, "bundled highlights")

vim.cmd("edit smoke.cm.spl")
assert(vim.bo.filetype == "simple", "Simple Code Mode .cm.spl filetype detection")

local sdk_fixture = vim.fn.tempname()
local sdk_query = sdk_fixture .. "/src/compiler/10.frontend/parser/treesitter/queries"
local legacy_query = sdk_fixture .. "/src/compiler/parser/treesitter/queries"
local workspace = sdk_fixture .. "/examples/project"
local treesitter = require("simple.treesitter")
local query = vim.fn.readfile(root .. "/after/queries/simple/highlights.scm")
vim.fn.mkdir(sdk_query, "p")
vim.fn.mkdir(legacy_query, "p")
vim.fn.mkdir(workspace, "p")
vim.fn.writefile(query, sdk_query .. "/highlights.scm")
vim.fn.writefile(query, legacy_query .. "/highlights.scm")
vim.cmd.cd(vim.fn.fnameescape(workspace))
local query_path = treesitter._find_project_queries()
vim.fn.delete(sdk_query .. "/highlights.scm")
local legacy_path = treesitter._find_project_queries()
vim.cmd.cd(vim.fn.fnameescape(root))
assert(query_path and vim.fs.normalize(query_path) == vim.fs.normalize(sdk_query), "canonical SDK queries")
assert(legacy_path and vim.fs.normalize(legacy_path) == vim.fs.normalize(legacy_query), "legacy SDK queries")

local plugin = require("simple")
local config = require("simple.config")
assert(config.defaults.code_mode.enabled == false, "code_mode opt-in default")
assert(
  config.defaults.code_mode.cmd[1] == "simple" and config.defaults.code_mode.cmd[2] == "code-mode",
  "code_mode default cmd"
)
assert(config.defaults.code_mode.mcp_profile == "code-mode", "code_mode default mcp_profile")
assert(config.defaults.code_mode.auto_enable_cm_spl == true, "code_mode default auto_enable_cm_spl")

plugin.setup({
  lsp = { enabled = false },
  math = { enabled = false },
  commands = { enabled = true },
  treesitter = { ensure_installed = false },
})
assert(vim.fn.exists(":SimpleTest") == 2, "SimpleTest command")
assert(vim.fn.exists(":SimpleLspRestart") == 2, "SimpleLspRestart command")
assert(vim.fn.exists(":SimpleCodeModeSearch") == 2, "SimpleCodeModeSearch command")
assert(vim.fn.exists(":SimpleCodeModeDescribe") == 2, "SimpleCodeModeDescribe command")
assert(vim.fn.exists(":SimpleCodeModeCheck") == 2, "SimpleCodeModeCheck command")
assert(vim.fn.exists(":SimpleCodeModeRun") == 2, "SimpleCodeModeRun command")

local code_mode = require("simple.code_mode")
local cli_argv, cli_err = code_mode.build_cli_argv("search", { "lsp" })
assert(
  cli_argv
    and cli_argv[1] == "simple"
    and cli_argv[2] == "code-mode"
    and cli_argv[3] == "search"
    and cli_argv[4] == "lsp",
  cli_err or "code_mode build_cli_argv"
)
local mcp_argv, mcp_err = code_mode.build_mcp_argv({ "--profile", "code-mode" })
assert(
  mcp_argv
    and mcp_argv[1] == "simple"
    and mcp_argv[2] == "code-mode"
    and mcp_argv[3] == "serve"
    and mcp_argv[4] == "--stdio"
    and mcp_argv[5] == "--profile"
    and mcp_argv[6] == "code-mode",
  mcp_err or "code_mode build_mcp_argv"
)
local bad_subcmd, bad_subcmd_err = code_mode.build_cli_argv("", nil)
assert(bad_subcmd == nil and bad_subcmd_err:match("non%-empty"), "invalid code_mode subcmd rejected")
code_mode.setup({
  code_mode = {
    enabled = false,
    cmd = { "", "code-mode" },
    mcp_profile = "code-mode",
    auto_enable_cm_spl = true,
  },
})
local bad_cm_cmd, bad_cm_err = code_mode.build_cli_argv("check", { "smoke.cm.spl" })
assert(bad_cm_cmd == nil and bad_cm_err:match("non%-empty"), "invalid code_mode cmd rejected")
code_mode.setup(plugin.config)

vim.cmd("edit smoke.spl")
local spl_buf = vim.api.nvim_get_current_buf()
vim.cmd("edit smoke.cm.spl")
local cm_buf = vim.api.nvim_get_current_buf()
assert(code_mode.is_code_mode_buffer(spl_buf) == false, "plain .spl not code_mode when disabled")
assert(code_mode.is_code_mode_buffer(cm_buf) == true, ".cm.spl auto-enabled for code_mode")

code_mode.setup({
  code_mode = {
    enabled = false,
    cmd = { "simple", "code-mode" },
    mcp_profile = "code-mode",
    auto_enable_cm_spl = false,
  },
})
assert(code_mode.is_code_mode_buffer(cm_buf) == false, ".cm.spl disabled when auto_enable_cm_spl is false")

code_mode.setup({
  code_mode = {
    enabled = true,
    cmd = { "simple", "code-mode" },
    mcp_profile = "code-mode",
    auto_enable_cm_spl = false,
  },
})
assert(code_mode.is_code_mode_buffer(spl_buf) == true, "all buffers code_mode when enabled is true")
code_mode.setup(plugin.config)

local commands = require("simple.commands")
local orig_open_terminal = commands._open_terminal
local captured_argv = {}
commands._open_terminal = function(argv)
  table.insert(captured_argv, argv)
end
vim.cmd("SimpleCodeModeSearch lsp")
vim.cmd("SimpleCodeModeDescribe simple.lsp.hover")
vim.cmd("SimpleCodeModeCheck smoke.cm.spl")
vim.cmd("SimpleCodeModeRun smoke.cm.spl")
commands._open_terminal = orig_open_terminal
assert(#captured_argv == 4, "SimpleCodeMode commands invoke terminal helper")
assert(
  captured_argv[1][1] == "simple"
    and captured_argv[1][2] == "code-mode"
    and captured_argv[1][3] == "search"
    and captured_argv[1][4] == "lsp",
  "SimpleCodeModeSearch argv"
)
assert(
  captured_argv[2][1] == "simple"
    and captured_argv[2][2] == "code-mode"
    and captured_argv[2][3] == "describe"
    and captured_argv[2][4] == "simple.lsp.hover",
  "SimpleCodeModeDescribe argv"
)
assert(
  captured_argv[3][1] == "simple"
    and captured_argv[3][2] == "code-mode"
    and captured_argv[3][3] == "check"
    and captured_argv[3][4] == "smoke.cm.spl",
  "SimpleCodeModeCheck argv"
)
assert(
  captured_argv[4][1] == "simple"
    and captured_argv[4][2] == "code-mode"
    and captured_argv[4][3] == "run"
    and captured_argv[4][4] == "smoke.cm.spl",
  "SimpleCodeModeRun argv"
)

local lsp = require("simple.lsp")
local default_lsp_settings = lsp._build_settings({ settings = {} }, { enabled = false, mcp_profile = "code-mode" })
assert(default_lsp_settings.simple == nil, "LSP settings unchanged when code_mode disabled")
local enabled_lsp_settings = lsp._build_settings(
  { settings = { simple = { existing = true } } },
  { enabled = true, mcp_profile = "code-mode" }
)
assert(enabled_lsp_settings.simple.existing == true, "LSP existing simple settings preserved")
assert(enabled_lsp_settings.simple.codeMode.enabled == true, "LSP codeMode.enabled merged")
assert(enabled_lsp_settings.simple.codeMode.profile == "code-mode", "LSP codeMode.profile merged")
local binary = vim.env.SIMPLE_NVIM_SDK
local cmd, err = lsp._find_server_cmd(root, { cmd = { binary or vim.v.progpath, "lsp" } })
assert(cmd and cmd[2] == "lsp", err or "LSP argv")
local bad, why = lsp._find_server_cmd(root, { cmd = { "", "lsp" } })
assert(bad == nil and why:match("non%-empty"), "invalid LSP argv rejected")

if binary then
  local workspace = assert(vim.env.SIMPLE_NVIM_WORKSPACE, "set SIMPLE_NVIM_WORKSPACE to a Simple project checkout")
  vim.cmd.cd(vim.fn.fnameescape(workspace))
  vim.cmd("edit src/smoke.spl")
  local id = lsp._start_for_buffer(0, { cmd = cmd, root_markers = { "package.sdn", ".git" } })
  assert(id, "Simple LSP process start")
  local client = assert(vim.lsp.get_client_by_id(id), "Simple LSP client")
  local initialized = vim.wait(20000, function() return client.initialized end, 50)
  client:stop(true)
  assert(initialized, "Simple LSP initialize handshake")
  print("STATUS: PASS simple.nvim SDK handshake")
end

print("STATUS: PASS simple.nvim standalone headless smoke")
