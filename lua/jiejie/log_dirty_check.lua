local helpers = require("jiejie.log_buffer_helpers")
local api = require("jiejie.api")
local log_buffer = require("jiejie.log_buffer")
local context = require("jiejie.context")

local function is_dirty(buf, key)
  if helpers.is_valid(buf) then
    return bit.band(vim.b[buf].jiejie_dirty or 0, key) > 0
  end
end

local function set_dirty(buf, key)
  if helpers.is_valid(buf) then
    vim.b[buf].jiejie_dirty = bit.bor(vim.b[buf].jiejie_dirty or 0, key)
    return true
  end
end

--- Opeations that help with invalidating log data
local M = {}

M.DIRTY_CONTENT = 2 ^ 0
M.DIRTY_CURSOR = 2 ^ 1
M.DIRTY_WORKSPACE = 2 ^ 2

function M.dirty_check()
  if not vim.b.jiejie_dirty or vim.b.jiejie_dirty == 0 or not vim.b.jiejie_root then
    return
  end
  local bufid = vim.api.nvim_get_current_buf()
  local ctx = context.get_context(vim.b.jiejie_root)
  if not ctx or context.is_busy_locked(ctx.root) then
    return
  end
  ctx.buf = bufid -- work on the local buffer
  if M.dirty_check_workspace(bufid) then
    log_buffer.update_buffer_settings(ctx)
    M.dirty_clear(bufid, M.DIRTY_WORKSPACE)
  end
  if M.dirty_check_content(bufid) then
    local curpos_current = vim.api.nvim_win_get_cursor(0)
    local cleanup = function(_ctx)
      if _ctx then
        if M.dirty_check_cursor(bufid) and _ctx.curpos then
          api.set_cursor(0, _ctx.curpos)
        else
          api.set_cursor(0, curpos_current)
        end
      end
      M.dirty_clear(bufid)
    end
    if vim.startswith(vim.bo[bufid].filetype, "jiejie") then
      api.reload(ctx, cleanup, { on_notify = vim.notify })
    else
      vim.notify("Unknown file type, can't reload: " .. vim.bo[bufid].filetype, vim.log.levels.ERROR)
      return false, "Unknown file type, can't reload: " .. vim.bo[bufid].filetype
    end
  elseif M.dirty_check_cursor(bufid) then
    local pos = M.get_dirty_cursor(bufid)
    if pos then
      api.set_cursor(0, pos)
    end
    M.dirty_clear(bufid)
  end
end

function M.dirty_check_content(buf)
  return is_dirty(buf, M.DIRTY_CONTENT)
end

function M.dirty_check_cursor(buf)
  return is_dirty(buf, M.DIRTY_CURSOR)
end

function M.dirty_check_workspace(buf)
  return is_dirty(buf, M.DIRTY_WORKSPACE)
end

function M.get_dirty_cursor(buf)
  if helpers.is_valid(buf) then
    return vim.api.nvim_buf_get_var(buf, "jiejie_dirty_cursor") or { 1, 1 }
  end
  return { 1, 1 }
end

--- Clear dirty flags
--- @param buf number Buffer ID
--- @param flag? number Clear a specific flag instead of all flags
function M.dirty_clear(buf, flag)
  if helpers.is_valid(buf) then
    vim.api.nvim_buf_set_var(buf, "jiejie_dirty", flag and bit.band(vim.b[buf].jiejie_dirty or 0, bit.bnot(flag)) or 0)
    if not flag or bit.band(flag, M.DIRTY_CURSOR) ~= 0 then
      vim.api.nvim_buf_set_var(buf, "jiejie_dirty_cursor", nil)
    end
  end
end

--- Mark everything dirty to trigger a reload
--- @param buf number Buffer ID
function M.dirty_mark_everything(buf)
  vim.schedule(function()
    set_dirty(buf, bit.bor(M.DIRTY_CONTENT, M.DIRTY_CURSOR))
  end)
end

--- Run the autocommand that triggers a dirty check
function M.do_dirty_check()
  vim.schedule(function()
    vim.cmd.doau("User JiejieDirtyCheck")
  end)
end

--- Mark buffer content as dirty to trigger a reload
--- @param buf number Buffer ID
function M.dirty_mark_content(buf)
  vim.schedule(function()
    set_dirty(buf, M.DIRTY_CONTENT)
  end)
end

--- Mark content as dirty for all log buffers belonging to the same repository
--- (all workspaces sharing the same .jj/repo). If root is nil, marks all log buffers.
--- @param root? string Workspace root path
function M.dirty_mark_all_content(root)
  vim.schedule(function()
    local target_repo = root and context.get_repo_id(root) or nil
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if helpers.is_valid(buf) and vim.b[buf].jiejie_root and vim.startswith(vim.bo[buf].filetype, "jiejie") then
        if not target_repo or context.get_repo_id(vim.b[buf].jiejie_root) == target_repo then
          set_dirty(buf, M.DIRTY_CONTENT)
        end
      end
    end
  end)
end

--- Reload all affected visible log buffers belonging to the same repository,
--- and mark any hidden ones dirty so they reload on BufEnter.
--- @param root? string Workspace root path
function M.reload_affected(root)
  vim.schedule(function()
    local target_repo = root and context.get_repo_id(root) or nil
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if helpers.is_valid(buf) and vim.b[buf].jiejie_root and vim.startswith(vim.bo[buf].filetype, "jiejie") then
        if not target_repo or context.get_repo_id(vim.b[buf].jiejie_root) == target_repo then
          set_dirty(buf, M.DIRTY_CONTENT)
          local wins = vim.fn.win_findbuf(buf)
          if #wins > 0 then
            local buf_ctx = context.get_context(vim.b[buf].jiejie_root)
            if buf_ctx and not context.is_busy_locked(buf_ctx.root) then
              local winid = wins[1]
              local curpos_current = vim.api.nvim_win_get_cursor(winid)
              local reload_ctx = vim.tbl_extend("force", buf_ctx, { buf = buf })
              api.reload(reload_ctx, function(_ctx)
                if _ctx and vim.api.nvim_win_is_valid(winid) and vim.api.nvim_win_get_buf(winid) == buf then
                  api.set_cursor(winid, curpos_current)
                end
                M.dirty_clear(buf)
              end, { allow_background = true, on_notify = vim.notify })
            end
          end
        end
      end
    end
  end)
end

--- Mark cursor position as dirty to trigger a reload
--- @param ctx Context context
function M.dirty_mark_cursor(ctx)
  vim.schedule(function()
    if set_dirty(ctx.buf, M.DIRTY_CURSOR) then
      vim.api.nvim_buf_set_var(ctx.buf, "jiejie_dirty_cursor", ctx.curpos)
    end
  end)
end

--- Mark workspace as dirty to trigger a reload
--- @param buf number Buffer ID
function M.dirty_mark_workspace(buf)
  vim.schedule(function()
    set_dirty(buf, M.DIRTY_WORKSPACE)
  end)
end

--- Setup dirty checking for current buffer
--- @param ctx Context context
--- @return Context
function M.setup_buffer(ctx)
  vim.b[ctx.buf].jiejie_dirty = 0
  local group = vim.api.nvim_create_augroup("JiejieDirtyCheck_" .. ctx.buf, { clear = true })
  vim.api.nvim_create_autocmd({ "BufEnter", "FocusGained" }, {
    group = group,
    buffer = ctx.buf,
    callback = M.dirty_check,
  })
  return ctx
end

--- Setup dirty checking
function M.setup()
  vim.api.nvim_create_autocmd("User", {
    pattern = "JiejieDirtyCheck",
    callback = M.dirty_check,
  })
end

return M
