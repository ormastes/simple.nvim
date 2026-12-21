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
plugin.setup({
  lsp = { enabled = false },
  math = { enabled = false },
  commands = { enabled = true },
  treesitter = { ensure_installed = false },
})
assert(vim.fn.exists(":SimpleTest") == 2, "SimpleTest command")
assert(vim.fn.exists(":SimpleLspRestart") == 2, "SimpleLspRestart command")

local lsp = require("simple.lsp")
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
