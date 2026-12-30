-- lua/simple/code_mode.lua
-- Opt-in Simple Code Mode integration for simple.nvim

local M = {}

---@type SimpleConfig|SimpleCodeModeConfig|nil
M._config = nil

--- Resolve the active code_mode configuration section.
---@return SimpleCodeModeConfig
local function get_code_mode_cfg()
  local cfg = M._config
  if cfg and type(cfg.code_mode) == "table" then
    return cfg.code_mode
  end
  if
    cfg
    and (cfg.cmd ~= nil or cfg.enabled ~= nil or cfg.mcp_profile ~= nil or cfg.auto_enable_cm_spl ~= nil)
  then
    return cfg
  end
  local ok, config_mod = pcall(require, "simple.config")
  if ok and config_mod and config_mod.defaults and config_mod.defaults.code_mode then
    return config_mod.defaults.code_mode
  end
  return {
    enabled = false,
    cmd = { "simple", "code-mode" },
    mcp_profile = "code-mode",
    auto_enable_cm_spl = true,
  }
end

--- Setup Simple Code Mode support.
---@param cfg SimpleConfig|SimpleCodeModeConfig|nil
function M.setup(cfg)
  M._config = cfg
end

--- Return true when Code Mode is active for the given buffer.
--- Enabled globally when code_mode.enabled is true, or automatically
--- for *.cm.spl buffers when code_mode.auto_enable_cm_spl is true.
---@param bufnr? integer Buffer number (defaults to current buffer 0)
---@return boolean
function M.is_code_mode_buffer(bufnr)
  local cm = get_code_mode_cfg()
  if cm.enabled then
    return true
  end
  if not cm.auto_enable_cm_spl then
    return false
  end

  local target = bufnr or 0
  if target ~= 0 and not vim.api.nvim_buf_is_valid(target) then
    return false
  end

  local name = vim.api.nvim_buf_get_name(target)
  if type(name) ~= "string" or name == "" then
    return false
  end
  return name:match("%.cm%.spl$") ~= nil
end

--- Build and validate argv for `simple code-mode <subcmd> ...`.
---@param subcmd string
---@param extra_args? string[]
---@return string[]|nil argv, string|nil err
function M.build_cli_argv(subcmd, extra_args)
  local cm = get_code_mode_cfg()
  local base_cmd = cm.cmd

  if type(base_cmd) ~= "table" or #base_cmd == 0 then
    return nil, "code_mode.cmd must be a non-empty list of strings"
  end

  local argv = {}
  for i, arg in ipairs(base_cmd) do
    if type(arg) ~= "string" or arg == "" then
      return nil, string.format("code_mode.cmd[%d] must be a non-empty string", i)
    end
    table.insert(argv, arg)
  end

  if type(subcmd) ~= "string" or subcmd == "" then
    return nil, "code_mode subcommand must be a non-empty string"
  end
  table.insert(argv, subcmd)

  if extra_args ~= nil then
    if type(extra_args) ~= "table" then
      return nil, "code_mode extra_args must be a list of non-empty strings"
    end
    for i, arg in ipairs(extra_args) do
      if type(arg) ~= "string" or arg == "" then
        return nil, string.format("code_mode extra_args[%d] must be a non-empty string", i)
      end
      table.insert(argv, arg)
    end
  end

  return argv, nil
end

--- Build and validate argv for `simple code-mode serve --stdio ...`.
---@param extra_args? string[]
---@return string[]|nil argv, string|nil err
function M.build_mcp_argv(extra_args)
  local args = { "--stdio" }
  if extra_args ~= nil then
    if type(extra_args) ~= "table" then
      return nil, "code_mode extra_args must be a list of non-empty strings"
    end
    for i, arg in ipairs(extra_args) do
      if type(arg) ~= "string" or arg == "" then
        return nil, string.format("code_mode extra_args[%d] must be a non-empty string", i)
      end
      table.insert(args, arg)
    end
  end
  return M.build_cli_argv("serve", args)
end

--- Resolve target file argument or current buffer filename.
---@param file? string
---@return string|nil
local function resolve_target_file(file)
  if type(file) == "string" then
    local trimmed = vim.trim(file)
    if trimmed ~= "" then
      return trimmed
    end
  end
  local current = vim.api.nvim_buf_get_name(0)
  if type(current) == "string" and current ~= "" then
    return current
  end
  return nil
end

--- Execute a Code Mode CLI subcommand in a terminal split.
---@param subcmd string
---@param extra_args? string[]
---@return boolean
local function run_cli(subcmd, extra_args)
  local argv, err = M.build_cli_argv(subcmd, extra_args)
  if not argv then
    vim.notify(err or "Invalid Simple Code Mode command", vim.log.levels.WARN)
    return false
  end
  require("simple.commands")._open_terminal(argv)
  return true
end

--- Search Simple Code Mode tools.
---@param query? string
---@return boolean
function M.search(query)
  local extra = {}
  if type(query) == "string" then
    local trimmed = vim.trim(query)
    if trimmed ~= "" then
      table.insert(extra, trimmed)
    end
  end
  return run_cli("search", extra)
end

--- Describe a Simple Code Mode tool by ID.
---@param tool_id string
---@return boolean
function M.describe(tool_id)
  local trimmed = type(tool_id) == "string" and vim.trim(tool_id) or ""
  if trimmed == "" then
    vim.notify("SimpleCodeModeDescribe requires a tool ID", vim.log.levels.WARN)
    return false
  end
  return run_cli("describe", { trimmed })
end

--- Check a Simple Code Mode script (specified file or current buffer).
---@param file? string
---@return boolean
function M.check(file)
  local target = resolve_target_file(file)
  if not target then
    vim.notify("SimpleCodeModeCheck requires a file path or named buffer", vim.log.levels.WARN)
    return false
  end
  return run_cli("check", { target })
end

--- Run a Simple Code Mode script (specified file or current buffer).
---@param file? string
---@return boolean
function M.run(file)
  local target = resolve_target_file(file)
  if not target then
    vim.notify("SimpleCodeModeRun requires a file path or named buffer", vim.log.levels.WARN)
    return false
  end
  return run_cli("run", { target })
end

return M
