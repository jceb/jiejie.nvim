local jujutsu = require("jiejie.jujutsu")

local M = {}

local HAS_BUSY_OPT = vim.fn.exists("+busy") == 1

--- Active command per workspace root (key: root path, value: command string)
--- @type table<string, string>
local BUSY_LOCK = {}
--- Count of active non-locking commands per workspace root
--- @type table<string, integer>
local BUSY_INDICATOR = {}
--- Cached workspace contexts (key: root path)
--- @type table<string, Context>
local CONTEXTS = {}
--- Active background jobs per workspace root
--- @type table<string, table<any, {label: string, stop: fun()}>>
local ACTIVE_JOBS = {}

local function set_buf_busy(buf, busy)
  if not HAS_BUSY_OPT then
    return
  end
  if buf and vim.api.nvim_buf_is_valid(buf) then
    vim.bo[buf].busy = busy and 1 or 0
  end
end

local function sync_workspace_busy(root)
  if not root then
    return
  end
  local apply = function()
    local busy = BUSY_LOCK[root] ~= nil or BUSY_INDICATOR[root] ~= nil
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(buf) and vim.b[buf].jiejie_root == root then
        set_buf_busy(buf, busy)
      end
    end
  end
  if vim.in_fast_event() then
    vim.schedule(apply)
  else
    apply()
  end
end

--- Check whether a workspace currently has a running command that locks the execution of other commands
--- @param root? string Workspace root
--- @return boolean
function M.is_busy_locked(root)
  return root ~= nil and BUSY_LOCK[root] ~= nil
end

--- Check whether a workspace currently has a running command
--- @param root? string Workspace root
--- @return boolean
function M.is_busy(root)
  return root ~= nil and (BUSY_LOCK[root] ~= nil or (BUSY_INDICATOR[root] or 0) > 0)
end

--- Return the active command description for a busy workspace, if any
--- @param root? string Workspace root
--- @return string?
function M.get_busy(root)
  if root then
    return BUSY_LOCK[root]
  end
end

--- Mark a workspace as busy and update the 'busy' option on all its log buffers
--- @param ctx Context Context
--- @param cmd string Command description
--- @param lock boolean Whether the lock or the indicator shall be set
function M.set_busy(ctx, cmd, lock)
  if not ctx or not ctx.root then
    return
  end
  if lock then
    BUSY_LOCK[ctx.root] = cmd or "jj"
  else
    BUSY_INDICATOR[ctx.root] = (BUSY_INDICATOR[ctx.root] or 0) + 1
  end
  sync_workspace_busy(ctx.root)
end

--- Clear the busy state for a workspace and update the 'busy' option on all its log buffers
--- @param ctx Context Context
--- @param lock? boolean Clear only the lock (`true`), only the indicator (`false`), or both (`nil`)
function M.clear_busy(ctx, lock)
  if not ctx or not ctx.root then
    return
  end
  if lock == true then
    BUSY_LOCK[ctx.root] = nil
  elseif lock == false then
    local count = (BUSY_INDICATOR[ctx.root] or 0) - 1
    BUSY_INDICATOR[ctx.root] = count > 0 and count or nil
  else
    BUSY_LOCK[ctx.root] = nil
    BUSY_INDICATOR[ctx.root] = nil
  end
  sync_workspace_busy(ctx.root)
end

--- Sync the 'busy' option for a single buffer based on its workspace state
--- @param buf number Buffer ID
--- @param root? string Workspace root
function M.sync_busy(buf, root)
  set_buf_busy(buf, M.is_busy(root))
end

--- Register an active background job for a workspace
--- @param ctx? Context Context
--- @param handle any Job handle (SystemObj or job_id)
--- @param label string Command label
--- @param stop fun() Function to terminate the job
function M.register_job(ctx, handle, label, stop)
  if not ctx or not ctx.root or handle == nil then
    return
  end
  ACTIVE_JOBS[ctx.root] = ACTIVE_JOBS[ctx.root] or {}
  ACTIVE_JOBS[ctx.root][handle] = { label = label or "jj", stop = stop }
end

--- Unregister an active background job for a workspace
--- @param ctx? Context Context
--- @param handle any Job handle (SystemObj or job_id)
function M.unregister_job(ctx, handle)
  if not ctx or not ctx.root or handle == nil then
    return
  end
  local jobs = ACTIVE_JOBS[ctx.root]
  if jobs then
    jobs[handle] = nil
    if next(jobs) == nil then
      ACTIVE_JOBS[ctx.root] = nil
    end
  end
end

--- Stop all active background jobs for a workspace
--- @param root? string Workspace root
--- @return string[] stopped Labels of stopped commands
function M.stop_jobs(root)
  if not root then
    return {}
  end
  local jobs = ACTIVE_JOBS[root]
  if not jobs then
    return {}
  end
  ACTIVE_JOBS[root] = nil
  local stopped = {}
  for _, job in pairs(jobs) do
    table.insert(stopped, job.label)
    pcall(job.stop)
  end
  BUSY_LOCK[root] = nil
  BUSY_INDICATOR[root] = nil
  sync_workspace_busy(root)
  return stopped
end

--- Notify the user that a command is already running in the workspace
--- @param root? string Workspace root
function M.notify_busy(root)
  local active = M.get_busy(root)
  local msg = active and ("Another jj command is already running in this workspace (" .. active .. "). Ignoring command.")
    or "Another jj command is already running in this workspace. Ignoring command."
  vim.schedule(function()
    vim.notify(msg, vim.log.levels.WARN)
  end)
end

-- Each repository can have its own log buffer - one repository
-- Key: Absolute path to the repository
-- Value:
--- @class Context
--- @field root string Repository root
--- @field buf? number Buffer id for the current operation
--- @field bufs? {log?: number, oplog?: number, evolog?: number} IDs of well-known buffers
--- @field curpos? table Cursor position on current change
--- @field log_revisions? number Number of log revisions to display

--- Resolve the canonical .jj/repo path for a workspace root.
--- All workspaces sharing the same Jujutsu repository resolve to the same path.
--- @param root? string Workspace root path
--- @return string?
function M.get_repo_id(root)
  if not root or root == "" then
    return nil
  end
  local jj_dir = vim.fs.joinpath(root, ".jj")
  local repo_entry = vim.fs.joinpath(jj_dir, "repo")
  local stat = vim.uv.fs_stat(repo_entry)
  if not stat then
    return vim.uv.fs_realpath(root) or root
  end
  if stat.type == "file" then
    local fd = vim.uv.fs_open(repo_entry, "r", tonumber("444", 8))
    if fd then
      local content = vim.uv.fs_read(fd, stat.size, 0)
      vim.uv.fs_close(fd)
      if content then
        local target = vim.trim(content)
        if target ~= "" then
          if not vim.startswith(target, "/") then
            target = vim.fs.joinpath(jj_dir, target)
          end
          return vim.fn.fnamemodify(vim.uv.fs_realpath(target) or vim.fs.normalize(target), ":h:h")
        end
      end
    end
  end
  return vim.fn.fnamemodify(vim.uv.fs_realpath(repo_entry) or repo_entry, ":h:h")
end

--- Get an existing repository context, or create a empty one one
--- @param root? string Root directory of repository
--- @return Context?
function M.get_context(root)
  local root_local = root or jujutsu.get_root(root)
  if not root_local then
    return
  end
  if CONTEXTS[root_local] then
    return CONTEXTS[root_local]
  end
  CONTEXTS[root_local] = {
    root = root_local,
    buf = nil,
    curpos = nil,
  }
  return CONTEXTS[root_local]
end

--- Get an existing repository context, or create a empty one one
--- @param ctx Context Context do update
--- @return Context
function M.set_context(ctx)
  CONTEXTS[ctx.root] = ctx
  return CONTEXTS[ctx.root]
end

--- Remove a workspace context
--- @param root string Workspace root path
function M.remove_context(root)
  if not root or root == "" then
    return
  end
  local normalized = root:gsub("/$", "")
  CONTEXTS[root] = nil
  CONTEXTS[normalized] = nil
  BUSY_LOCK[root] = nil
  BUSY_LOCK[normalized] = nil
  BUSY_INDICATOR[root] = nil
  BUSY_INDICATOR[normalized] = nil
  ACTIVE_JOBS[root] = nil
  ACTIVE_JOBS[normalized] = nil
end

--- Configure context for current buffer
--- @param ctx Context context
--- @return Context
function M.setup_buffer(ctx)
  local buf = ctx.buf or vim.api.nvim_get_current_buf()
  vim.b[buf].jiejie_root = ctx.root
  M.sync_busy(buf, ctx.root)
  local group = vim.api.nvim_create_augroup("JiejieBusy_" .. buf, { clear = true })
  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    buffer = buf,
    callback = function(ev)
      M.sync_busy(ev.buf, vim.b[ev.buf].jiejie_root)
    end,
  })
  return ctx
end

--- Configure context
function M.setup()
  CONTEXTS = {}
  BUSY_LOCK = {}
  BUSY_INDICATOR = {}
  ACTIVE_JOBS = {}
end

return M
