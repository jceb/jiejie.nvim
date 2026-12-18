local api = require("jiejie.api")
local buffer = require("jiejie.buffer")
local config = require("jiejie.config")
local helpers = require("jiejie.log_buffer_helpers")

--- Opeations that manipulate the log buffer
local M = {}

--- Setup log buffer
--- @param ctx Context context
--- @param _type JiejieBufferType Buffer type
--- @return Context
function M.setup_buffer(ctx, _type)
  local winid = nil
  local tmp_winid = vim.api.nvim_get_current_win()
  local bufid = vim.api.nvim_win_get_buf(tmp_winid)
  -- For some reason, the current window does not contain the exepected jiejie buffer. Hunt for it.
  if bufid ~= ctx.buf then
    local wins = vim.api.nvim_list_wins()
    for _, _winid in ipairs(wins) do
      if vim.api.nvim_win_get_buf(_winid) == ctx.buf then
        winid = _winid
        break
      end
    end
  else
    winid = tmp_winid
  end
  if not winid then
    vim.notify("Failed to find jiejie buffer window", vim.log.levels.ERROR)
    return ctx
  end
  vim.bo[ctx.buf].buftype = "nowrite"
  vim.bo[ctx.buf].modeline = false
  vim.bo[ctx.buf].readonly = true
  vim.bo[ctx.buf].modifiable = false
  vim.bo[ctx.buf].bufhidden = "delete"
  vim.bo[ctx.buf].softtabstop = 4
  vim.bo[ctx.buf].tabstop = 4
  vim.bo[ctx.buf].undolevels = -1
  vim.bo[ctx.buf].swapfile = false
  vim.wo[winid][0].number = false
  vim.wo[winid][0].foldmethod = "syntax"
  vim.wo[winid][0].foldtext = "v:folddashes.substitute(substitute(getline(v:foldstart),'⌠.*','','g'), '[†‡]', '', 'g')"
  vim.wo[winid][0].relativenumber = false
  if vim.version.ge(vim.version(), "0.13.0-dev") then
    vim.wo[winid][0].winpinned = true
    M.update_buffer_settings(ctx)
  end
  vim.wo[winid][0].conceallevel = 2
  vim.wo[winid][0].concealcursor = "nvic"
  vim.wo[winid][0].listchars = "tab:  "
  local kind = _type == buffer.BUFFER_TYPE.OPLOG and "oplog" or _type == buffer.BUFFER_TYPE.EVOLOG and "evolog" or "log"
  local mappings = require(
    _type == buffer.BUFFER_TYPE.OPLOG and "jiejie.oplog_buffer_mappings"
      or _type == buffer.BUFFER_TYPE.EVOLOG and "jiejie.evolog_buffer_mappings"
      or "jiejie.log_buffer_mappings"
  )
  -- Collect keys and single-character prefixes used by jiejie mappings per mode
  -- so we don't map them to <Nop> (which blocks which-key triggers on prefix keys)
  local used_keys = { n = {}, x = {} }
  for _, value in ipairs(mappings.nmaps) do
    ---@diagnostic disable-next-line: param-type-mismatch for some unknown reason the type can't be determined properly
    local effective = config.resolve_mapping_keys(kind, value.key)
    for _, key in ipairs(effective) do
      local modes = value.visual and { "n", "x" } or { "n" }
      for _, mode in ipairs(modes) do
        used_keys[mode][key] = true
        if #key > 1 and not vim.startswith(key, "<") then
          used_keys[mode][key:sub(1, 1)] = true
        end
      end
    end
  end
  for _, mode in ipairs({ "n", "x" }) do
    for _, key in ipairs({ "a", "A", "c", "C", "d", "D", "i", "I", "r", "R", "s", "S", "x", "X", "p", "P" }) do
      if not used_keys[mode][key] then
        -- disable keys that would cause a modification of the buffer
        vim.keymap.set(mode, key, "<Nop>", { buffer = ctx.buf })
      end
    end
  end
  --- @param fn fun(args?: WithArgs): boolean Callback function
  --- @param opts? WithOpts Options
  local with_root_context = function(fn, opts)
    return helpers.with_context(ctx.root, fn, opts)
  end
  for _, value in ipairs(mappings.nmaps) do
    ---@diagnostic disable-next-line: param-type-mismatch for some unknown reason the type can't be determined properly
    local effective, plugs = config.resolve_mapping_keys(kind, value.key)
    for i, key in ipairs(effective) do
      local plug_key = plugs[i]
      local modes = value.visual and { "n", "x" } or "n"
      local plug = "<Plug>(jiejie-" .. plug_key .. ")"
      local fn = with_root_context(value.fn)
      vim.keymap.set(modes, key, plug, { desc = value.desc, nowait = true, buffer = ctx.buf })
      vim.keymap.set(modes, plug, fn, { desc = value.desc, buffer = ctx.buf })
      if value.with_force then
        local force_plug = "<Plug>(jiejie-!" .. plug_key .. ")"
        vim.keymap.set(modes, "!" .. key, force_plug, { desc = "Force: " .. value.desc, nowait = true, buffer = ctx.buf })
        vim.keymap.set(modes, force_plug, helpers.with_force(fn), { desc = "Force: " .. value.desc, buffer = ctx.buf })
      end
    end
  end
  -- Set filetype after registering keymaps so FileType autocmds (e.g. which-key) see all buffer-local keymaps
  vim.bo[ctx.buf].filetype = _type == buffer.BUFFER_TYPE.OPLOG and "jiejie_oplog" or _type == buffer.BUFFER_TYPE.EVOLOG and "jiejie_evolog" or "jiejie"
  buffer.register_which_key_groups(ctx.buf, mappings.groups)
  -- Place cursor on the current change
  if ctx.curpos then
    api.set_cursor(winid, ctx.curpos)
  end
  if _type == buffer.BUFFER_TYPE.LOG then
    require("jiejie.log_diff").setup_buffer(ctx)
    require("jiejie.log_view").setup_buffer(ctx)
  end
  require("jiejie.log_dirty_check").setup_buffer(ctx)
  require("jiejie.context").setup_buffer(ctx)
  return ctx
end

--- Updates buffer settings
--- @param ctx Context context
function M.update_buffer_settings(ctx)
  if vim.version.ge(vim.version(), "0.13.0-dev") then
    local winid = nil
    local tmp_winid = vim.api.nvim_get_current_win()
    local bufid = vim.api.nvim_win_get_buf(tmp_winid)
    -- For some reason, the current window does not contain the exepected jiejie buffer. Hunt for it.
    if bufid ~= ctx.buf then
      local wins = vim.api.nvim_list_wins()
      for _, _winid in ipairs(wins) do
        if vim.api.nvim_win_get_buf(_winid) == ctx.buf then
          winid = _winid
          break
        end
      end
    else
      winid = tmp_winid
    end
    api.workspace_list(ctx, function(workspaces)
      local workspace = nil
      for _, ws in ipairs(workspaces) do
        if ws.root == ctx.root then
          workspace = ws.name
          break
        end
      end
      if workspace then
        ctx.workspace = workspace
        require("jiejie.context").set_context(ctx)
      end
      vim.wo[winid][0].winbar = "[ws] " .. (workspace or "<unknown>") .. " " .. ctx.root
    end, { on_notify = vim.notify })
  end
end

return M
