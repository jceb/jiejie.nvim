local parsers = require("jiejie.parsers")

--- Opeations that manipulate the buffer / window
local M = {}

--- Create a header
--- @param key string Header key
--- @param value string Header value
function M.create_header(key, value)
  return key .. ": " .. value
end

--- Render log output in buffer and return the suggested cursor position after applying the change
--- @param ctx Context context
--- @param data string[] jj log output to display
--- @param headers? string[] headers added before the data
--- @return table
function M.render(ctx, data, headers)
  if headers and #headers > 0 then
    M.buf_set_lines(ctx, vim.list_extend(headers, { "" }), 0, -1)
  end
  local headers_offset = headers and #headers or 0
  if data[#data] == "" then
    data[#data] = nil
  end
  M.buf_set_lines(ctx, data, -1, -1)
  for i = 1, #data do
    local match = vim.regex("^[─╯│ ]*@  \\zs"):match_str(data[i])
    if match then
      ctx.curpos = { i + headers_offset, match }
      break
    end
  end
  return ctx.curpos
end

--- Set lines in current buffer
--- @param ctx Context context
--- @param data string[] jj log output to display
--- @param start? number jj log output to display
--- @param end_? number jj log output to display
function M.buf_set_lines(ctx, data, start, end_)
  assert(ctx, "Context not provided: ctx")
  assert(data, "Data not provided: data")
  local modifiable = vim.bo[ctx.buf].modifiable
  local readonly = vim.bo[ctx.buf].readonly
  vim.bo[ctx.buf].modifiable = true
  vim.bo[ctx.buf].readonly = false
  vim.api.nvim_buf_set_lines(ctx.buf, start and start or 0, end_ and end_ or -1, false, data)
  vim.bo[ctx.buf].modified = false
  vim.bo[ctx.buf].readonly = readonly
  vim.bo[ctx.buf].modifiable = modifiable
end

--- Render file contents
--- @param ctx Context context
--- @param data string[] jj log output to display
--- @param opts? {filetype?: string} Options
function M.render_file(ctx, data, opts)
  assert(ctx, "Context not provided: ctx")
  assert(data, "Data not provided: data")
  local lopts = opts or {}
  vim.bo[ctx.buf].modifiable = true
  vim.bo[ctx.buf].readonly = false
  if data[#data] == "" then
    data[#data] = nil
  end
  vim.api.nvim_buf_set_lines(ctx.buf, 0, -1, false, data)
  vim.bo[ctx.buf].modified = false
  vim.bo[ctx.buf].readonly = true
  vim.bo[ctx.buf].modifiable = false
  if lopts.filetype then
    vim.bo[ctx.buf].filetype = lopts.filetype
  end
end

--- @enum JiejieBufferType
M.BUFFER_TYPE = {
  LOG = 2 ^ 0,
  OPLOG = 2 ^ 1,
  EVOLOG = 2 ^ 2,
}

--- Focus buffer in current tab
--- @param ctx Context context
--- @param opts? {vertical?: boolean, buffer_type?: JiejieBufferType, change?: Change}
--- - vertical: Split window vertically, instead of horizontally
--- - buffer_type: Jiejie buffer type to focus
--- @return Context
function M.focus(ctx, opts)
  local helpers = require("jiejie.log_buffer_helpers")
  local lopts = opts or {}
  if lopts.buffer_type == M.BUFFER_TYPE.OPLOG then
    ctx.buf = ctx.bufs and ctx.bufs.oplog and ctx.bufs.oplog
  elseif lopts.buffer_type == M.BUFFER_TYPE.EVOLOG then
    ctx.buf = ctx.bufs and ctx.bufs.evolog and ctx.bufs.evolog
  else
    ctx.buf = ctx.bufs and ctx.bufs.log and ctx.bufs.log
  end
  ctx.buf = helpers.is_valid(ctx.buf)
  local filename = parsers.join_url({
    root = ctx.root,
    is_log = lopts.buffer_type == M.BUFFER_TYPE.LOG,
    is_oplog = lopts.buffer_type == M.BUFFER_TYPE.OPLOG,
    is_evolog = lopts.buffer_type == M.BUFFER_TYPE.EVOLOG,
    revision = lopts.change and lopts.change.id,
    workspace = ctx.workspace or "default",
  })
  if ctx.buf == nil then
    -- If buffer doesn't exist, open a new one
    if lopts.vertical then
      vim.cmd.vs(vim.fn.fnameescape(filename))
    else
      vim.cmd.sp(vim.fn.fnameescape(filename))
    end
    return ctx
  end
  local bufid = vim.api.nvim_get_current_buf()
  if bufid == ctx.buf then
    return ctx
  end
  local wins = vim.api.nvim_tabpage_list_wins(0)
  for _, winid in ipairs(wins) do
    if vim.api.nvim_win_get_buf(winid) == ctx.buf then
      vim.api.nvim_tabpage_set_win(0, winid)
      if lopts.buffer_type == M.BUFFER_TYPE.EVOLOG and vim.fn.expand("%") ~= filename then
        vim.cmd.e(vim.fn.fnameescape(filename))
      end
      return ctx
    end
  end
  if lopts.vertical then
    vim.cmd.vs(vim.fn.fnameescape(filename))
  else
    vim.cmd.sp(vim.fn.fnameescape(filename))
  end
  local log_buffer = require("jiejie.log_buffer")
  if lopts.buffer_type == M.BUFFER_TYPE.OPLOG then
    log_buffer.setup_buffer(ctx, M.BUFFER_TYPE.OPLOG)
  elseif lopts.buffer_type == M.BUFFER_TYPE.EVOLOG then
    log_buffer.setup_buffer(ctx, M.BUFFER_TYPE.EVOLOG)
  else
    log_buffer.setup_buffer(ctx, M.BUFFER_TYPE.LOG)
  end
  return ctx
end

--- Toggle visibility of a jiejie log buffer in the current tabpage
--- @param ctx Context context
--- @param opts? {vertical?: boolean, buffer_type?: JiejieBufferType, change?: Change}
--- @return boolean opened True if opened/focused, false if closed
function M.toggle(ctx, opts)
  local helpers = require("jiejie.log_buffer_helpers")
  local lopts = opts or {}
  local target_buf
  if lopts.buffer_type == M.BUFFER_TYPE.OPLOG then
    target_buf = ctx.bufs and ctx.bufs.oplog
  elseif lopts.buffer_type == M.BUFFER_TYPE.EVOLOG then
    target_buf = ctx.bufs and ctx.bufs.evolog
  else
    target_buf = ctx.bufs and ctx.bufs.log
  end
  target_buf = helpers.is_valid(target_buf)
  if target_buf then
    for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.api.nvim_win_get_buf(winid) == target_buf then
        if #vim.api.nvim_tabpage_list_wins(0) > 1 then
          vim.api.nvim_win_close(winid, false)
        else
          vim.api.nvim_buf_delete(target_buf, { force = false })
        end
        return false
      end
    end
  end
  M.focus(ctx, opts)
  return true
end

--- Register keymap groups with which-key if available
--- @param buf number Buffer ID
--- @param groups? {key: string, group: string, visual?: boolean, with_force?: boolean, trigger?: boolean}[] Group definitions
function M.register_which_key_groups(buf, groups)
  if not groups or #groups == 0 then
    return
  end
  local ok, wk = pcall(require, "which-key")
  if not ok or type(wk.add) ~= "function" then
    return
  end
  local specs = {}
  local function add_group(key, group, modes, attach_trigger)
    table.insert(specs, { key, group = group, mode = #modes == 1 and modes[1] or modes, buffer = buf })
    if attach_trigger and type(wk.show) == "function" then
      for _, mode in ipairs(modes) do
        vim.keymap.set(mode, key, function()
          wk.show({ keys = key, mode = mode, global = false })
        end, { buffer = buf, desc = group })
      end
    end
  end
  for _, g in ipairs(groups) do
    local modes = g.visual and { "n", "x" } or { "n" }
    local attach_trigger = g.trigger ~= false
    add_group(g.key, g.group, modes, attach_trigger)
    if g.with_force then
      add_group("!" .. g.key, "Force: " .. g.group, modes, true)
    end
  end
  wk.add(specs)
end

return M
