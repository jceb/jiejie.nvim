local buffer = require("jiejie.buffer")
local context = require("jiejie.context")
local jujutsu = require("jiejie.jujutsu")
local log_diff = require("jiejie.log_diff")
local parsers = require("jiejie.parsers")
local timer = require("jiejie.timer")
local system = require("jiejie.system")
local config = require("jiejie.config")

--- Emit a notification if an `on_notify` callback is provided
--- @param opts? {on_notify?: fun(msg: string, level: integer)}
--- @param msg string
--- @param level? integer
local function emit_notify(opts, msg, level)
  if opts and opts.on_notify then
    opts.on_notify(msg, level or vim.log.levels.INFO)
  end
end

--- Start dummy editor in the background
--- @param ctx Context context
--- @param cmd string JJ command
--- @param args? string[] List of additional arguments
--- @param opts? {force?: boolean, on_exit?: fun(out: vim.SystemCompleted)} Options
--- - force Modify immutable change
--- - on_exit Modify immutable change
local function start_dummy_editor(ctx, cmd, args, opts)
  assert(ctx, "Context not provided: ctx")
  assert(cmd, "Command not provided: cmd")
  local lopts = opts or {}
  local editor, editor_err = jujutsu.create_dummy_editor()
  if not editor then
    emit_notify(lopts, editor_err or "Failed to create dummy editor", vim.log.levels.ERROR)
    return false, editor_err
  end
  local poll_timer
  local exited = false
  local exec = jujutsu.cli(ctx, cmd, {
    args = jujutsu.ignore_immutable(
      vim.list_extend({
        "--quiet",
        -- "--debug",
      }, args or {}),
      { force = lopts.force }
    ),
    sys_opts = {
      env = {
        EDITOR = editor.script,
      },
    },
    --- @param out vim.SystemCompleted
    on_exit = function(out)
      exited = true
      if poll_timer then
        timer.clear_interval(poll_timer)
      end
      -- cleanup remaining files
      editor.delete()
      if out.code == 0 then
        local log_dirty_check = require("jiejie.log_dirty_check")
        log_dirty_check.dirty_mark_all_content(ctx.root)
        log_dirty_check.do_dirty_check()
      elseif not lopts.on_exit then
        vim.schedule(function()
          emit_notify(lopts, "Modifying change failed, maybe it's immutable!", vim.log.levels.ERROR)
        end)
      end
      if lopts.on_exit then
        lopts.on_exit(out)
      end
    end,
  })
  if not exec or exited then
    editor.delete()
    return
  end
  -- wait for a maximum of 50msec * 100 = 5 sec for the editor to start
  local i = 1
  poll_timer = timer.set_interval(50, function(t)
    if exited or i > 100 then
      timer.clear_interval(t)
      return
    end
    i = i + 1
    local file = editor.get_edited_file()
    if file then
      timer.clear_interval(t)
      vim.schedule(function()
        -- Open the file locally
        vim.cmd.sp(file)
        -- Clejnup dummy editor
        local bufId = vim.api.nvim_win_get_buf(0)
        vim.api.nvim_set_option_value("bufhidden", "wipe", { buf = bufId })
        vim.api.nvim_create_autocmd({ "BufWipeout", "VimLeave" }, { buffer = bufId, callback = editor.exit })
      end)
    end
  end)
end

--- Commands that manipulate the log
local M = {}

--- Places cursor at the provided position, if it doesn't exceed the buffer's length
--- @param winid number Window id
--- @param pos [number, number] Cursor position
function M.set_cursor(winid, pos)
  local bufid = vim.api.nvim_win_get_buf(winid)
  local buf_lines = vim.api.nvim_buf_line_count(bufid)
  if pos[1] > buf_lines then
    pos[1] = buf_lines
  end
  vim.api.nvim_win_set_cursor(winid, pos)
end

--- Get the correct change ID if case the commit diverges
--- @param change Change Change
--- @param short? boolean Whether to return the short ID
function M.get_change_id(change, short)
  assert(change, "Change not provided: change")
  return change.divergent and change.commit_id or (short and change.id_short or change.id)
end

--- Constructs a change based on a id. Attention: the change is incomplete and you might run into issues using it!
--- Know what you're doing!
--- @param change_id string Change ID, e.g. "@"
--- @return Change
function M.construct_dummy_change(change_id)
  assert(change_id and change_id ~= "", "Change ID empty")
  return {
    id = change_id,
    id_short = change_id,
    commit_id = change_id,
    current_working_copy = change_id == "@",
    empty = false,
    description_first_line = "",
    bookmarks = {},
    tags = {},
    git_head = false,
    conflict = false,
    workspaces = {},
    immutable = change_id ~= "@" and true or false,
    email = "",
    linenr = 0,
    divergent = false,
    parents = 1,
  }
end

--- Get the list of ancestors or children for a change
--- @param ctx Context context
--- @param change Change Change
--- @param opts? {children?: boolean}
--- - children: Get the children instead of the ancestors
--- @return Change[]
function M.get_adjacent_changes(ctx, change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(change, "Change not provided: change")
  local lopts = opts or {}
  local log = require("jiejie.log")
  local cmd = "log"
  local args = { "-r", M.get_change_id(change) .. (lopts.children and "+" or "-"), "-T", log.template }
  local res = jujutsu.cli(ctx, cmd, { args = args })
  if not res then
    return {}
  end
  local ancestors = {}
  local log_lines = vim.split(vim.trim(res.stdout), "\n")
  for _, line in ipairs(log_lines) do
    local parent = parsers.parse_change(line, 0)
    if parent then
      table.insert(ancestors, parent)
    end
  end
  return ancestors
end

--- @class CliOpts
--- @field err_notify? boolean Send notification if an error occurs
--- @field err_continue? boolean Continue execution callback execution even if an error occurs
--- @field on_exit? fun(out: vim.SystemCompleted) Callback function is executed in a scheduled context
--- @field on_notify? fun(msg: string, level: integer) Notification callback

--- Reload buffer or error
--- @param ctx Context context
--- @param cmd string Command name that failed
--- @param opts? CliOpts
--- @return fun(out: vim.SystemCompleted)
function M.reload_or_error(ctx, cmd, opts)
  --- @param out vim.SystemCompleted
  return function(out)
    assert(ctx, "Context not provided: ctx")
    assert(cmd, "Command not provided: cmd")
    local lopts = opts or {}
    if out.signal and out.signal ~= 0 then
      return
    end
    if out.code ~= 0 and not lopts.err_continue then
      if lopts.err_notify or lopts.err_notify == nil then
        local msg = "Command failed with non-zero exit code: " .. out.code .. "\n\tjj " .. cmd
        vim.schedule(function()
          emit_notify(lopts, msg, vim.log.levels.ERROR)
        end)
      end
      return
    end
    local log_dirty_check = require("jiejie.log_dirty_check")
    log_dirty_check.dirty_mark_all_content(ctx.root)
    log_dirty_check.do_dirty_check()
    vim.schedule(function()
      vim.cmd.checktime() -- align vim's buffer status with the file system
      if lopts.on_exit then
        lopts.on_exit(out)
      end
    end)
  end
end

--- @enum ChangeStatus
M.CHANGE_STATUS = {
  CURRENT = "@",
  IMMUTABLE = "◆",
  CONFLICT = "×",
  MUTUABLE = "○",
}

--- @enum OperationChangeStatus
M.OPERATION_CHANGE_STATUS = {
  CURRENT = "@",
  HEAD = "○",
}

--- Notify if change is immutable and no force is applied
--- @param change Change current change
--- @param opts? {force?: boolean, on_notify?: fun(msg: string, level: integer)} Options
--- - force Edit immutable change
--- @return boolean
local function notify_immutable(change, opts)
  assert(change, "Change not provided: change")
  local lopts = opts or {}
  if not change.current_working_copy and change.immutable and not lopts.force then
    emit_notify(lopts, "Change `" .. M.get_change_id(change, true) .. "` is immutable, use force to modify it!", vim.log.levels.ERROR)
    return true
  end
  return false
end

--- @class Change
--- @field status ChangeStatus Change status
--- @field id string Change ID
--- @field id_short string Short change ID
--- @field empty boolean It's an empty change
--- @field description_first_line string First line of description
--- @field bookmarks string[] Bookmarks
--- @field tags string[] Tags
--- @field git_head boolean Git head is on this change
--- @field conflict boolean Change is in a state of conflict
--- @field workspaces string[] Workspaces whose working copy is on this change
--- @field immutable boolean Change is immutable
--- @field email string Author's email address
--- @field linenr number Line number in log buffer that contains change
--- @field divergent boolean Change ID corresponds to multiple commits
--- @field commit_id string Commit ID
--- @field current_working_copy boolean True for the working-copy commit that matches the current commit
--- @field signature? "good" | "unknown" | "invalid" Cryptographic signature status (nil if unsigned)
--- @field parents number Number of parent commits

--- @class OperationChange
--- @field status OperationChangeStatus Change status
--- @field id string Change ID
--- @field email string Author's email address
--- @field linenr number Line number in log buffer that contains change

--- @class ModificationType
M.MODIFICATION_TYPE = {
  DELETED = "D",
  MODIFIED = "M",
  ADDED = "A",
}

--- @class ModifiedFile
--- @field modification ModificationType Modification type
--- @field filename string File name
--- @field linenr number Line number in log buffer that contains filename

--- Show help window
--- @param topic? string Jiejie help topic
--- @param opts? {buffer_type?: JiejieBufferType} Options
function M.show_help(topic, opts)
  local lopts = opts or {}
  local prefix
  if lopts.buffer_type == buffer.BUFFER_TYPE.OPLOG then
    prefix = "jiejie-oplog-"
  elseif lopts.buffer_type == buffer.BUFFER_TYPE.EVOLOG then
    prefix = "jiejie-evolog-"
  else
    prefix = "jiejie-"
  end
  vim.cmd.h(prefix .. (topic or "maps"))
end

--- Adjust the displayed number of revisions
--- @param ctx Context context
--- Toggle diff for a change (or list of changes/files)
--- @param ctx Context context
--- @param change Change|Change[] Change data
--- @param opts? {file?: ModifiedFile, files?: ModifiedFile[], on_notify?: fun(msg: string, level: integer)} Options
--- - file File name
--- - files List of files (each with `.change`)
function M.toggle_diff(ctx, change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(change, "Change not provided: change")
  local lopts = opts or {}
  local items = {}
  if lopts.files then
    for _, f in ipairs(lopts.files) do
      if f.change then
        table.insert(items, { file = f, change = f.change })
      end
    end
  elseif lopts.file then
    table.insert(items, { file = lopts.file, change = change })
  else
    local changes = change.id and { change } or change
    for _, ch in ipairs(changes) do
      ---@diagnostic disable-next-line: param-type-mismatch
      for idx, line in ipairs(vim.fn.getbufline(ctx.buf, ch.linenr + 1, "$")) do
        local f = parsers.parse_filename(line, ch.linenr + idx)
        if f then
          table.insert(items, { file = f, change = ch })
        end
        local next_ch = parsers.parse_change(line, ch.linenr + idx)
        if next_ch then
          break
        end
      end
    end
  end
  table.sort(items, function(a, b)
    return a.file.linenr > b.file.linenr
  end)

  local to_show = {}
  for _, item in ipairs(items) do
    if log_diff.diff_shown(item.file, item.change, ctx) then
      log_diff.diff_hide(ctx, item.file, item.change)
    else
      table.insert(to_show, item)
    end
  end

  local target_linenr = lopts.file and lopts.file.linenr or (change.id and change.linenr) or (change[1] and change[1].linenr)
  local function restore_cursor()
    if not target_linenr then
      return
    end
    local winid = vim.api.nvim_get_current_win()
    local pos = vim.api.nvim_win_get_cursor(winid)
    local bufid = vim.api.nvim_win_get_buf(winid)
    if bufid == ctx.buf then
      M.set_cursor(winid, { target_linenr, pos[2] })
    end
  end

  if #to_show > 0 then
    log_diff.diff_show_many(ctx, to_show, {
      on_notify = lopts.on_notify,
      on_done = restore_cursor,
    })
  else
    restore_cursor()
  end
  return true
end

--- Close all open inline diffs in the log buffer
--- @param ctx Context context
--- @return integer closed Number of closed diffs
function M.close_all_diffs(ctx)
  assert(ctx, "Context not provided: ctx")
  return log_diff.diff_hide_all(ctx)
end

--- Open or focus jiejie window
--- @param ctx Context context
--- @param opts? {vertical?: boolean, buffer_type?: JiejieBufferType, change?: Change} Options
--- - vertical If a new window needs to be created, split it vertically?
--- - buffer_type: Jiejie buffer type to show
--- @return Context
function M.show_log(ctx, opts)
  assert(ctx, "Context not provided: ctx")
  local lopts = opts or {}
  buffer.focus(ctx, { vertical = lopts.vertical or false, buffer_type = lopts.buffer_type, change = lopts.change })
  return ctx
end

--- Toggle visibility of a jiejie log window in the current tabpage
--- @param ctx Context context
--- @param opts? {vertical?: boolean, buffer_type?: JiejieBufferType, change?: Change} Options
--- @return boolean opened True if opened/focused, false if closed
function M.toggle_log(ctx, opts)
  assert(ctx, "Context not provided: ctx")
  local lopts = opts or {}
  return buffer.toggle(ctx, { vertical = lopts.vertical or false, buffer_type = lopts.buffer_type, change = lopts.change })
end

--- List workspaces afresh via `jj workspace list`
--- @param ctx Context Context
--- @param callback fun(workspaces: Workspace[]) Callback receiving parsed workspaces
function M.workspace_list(ctx, callback, opts)
  assert(ctx, "Context not provided: ctx")
  assert(callback, "Callback not provided: callback")
  local lopts = opts or {}
  local template =
    'name ++ "†" ++ target.change_id().shortest() ++ "‡" ++ target.description().first_line() ++ "⌠" ++ target.working_copies().take(1).map(|item| item.root()) ++ "\n"'
  jujutsu.cli(ctx, "workspace", {
    args = { "list", "-T", template },
    on_exit = vim.schedule_wrap(function(out)
      if out.code ~= 0 then
        emit_notify(lopts, "Failed to list workspaces:\n" .. (out.stderr or ""), vim.log.levels.ERROR)
        return
      end
      local workspaces = {}
      for _, line in ipairs(vim.split(out.stdout or "", "\n")) do
        local ws = parsers.parse_workspace(line)
        if ws then
          if not ws.root then
            -- INFO: workaround since for the main workspace list doesn't return a root directory for an unknown reason
            ws.root = context.get_repo_id(ctx.root)
          end
          table.insert(workspaces, ws)
        end
      end
      callback(workspaces)
    end),
  })
end

--- Add a new workspace started after `src_change`
--- @param ctx Context Context
--- @param src_change Change Parent change for the new workspace
--- @param destination string Destination directory path
function M.workspace_add(ctx, src_change, destination, opts)
  assert(ctx, "Context not provided: ctx")
  assert(src_change, "Change not provided: src_change")
  assert(destination and destination ~= "", "Destination not provided")
  local lopts = opts or {}
  local dest = vim.fn.fnamemodify(vim.trim(destination), ":p"):gsub("/$", "")
  local cmd = "workspace"
  local args = { "add", "-r", M.get_change_id(src_change), dest }
  M.cli(ctx, cmd, {
    args = args,
    on_exit = M.reload_or_error(ctx, table.concat(vim.list_extend({ cmd }, args), " "), {
      on_notify = lopts.on_notify,
      on_exit = function()
        local log_dirty_check = require("jiejie.log_dirty_check")
        log_dirty_check.dirty_mark_workspace(ctx.buf)
        log_dirty_check.do_dirty_check()
        emit_notify(lopts, "Workspace created at " .. dest, vim.log.levels.INFO)
      end,
    }),
  })
end

--- Forget a workspace (keeps files on disk)
--- @param ctx Context Context
--- @param workspace Workspace Workspace to forget
--- @param opts? {on_notify?: fun(msg: string, level: integer)}
function M.workspace_forget(ctx, workspace, opts)
  assert(ctx, "Context not provided: ctx")
  assert(workspace and workspace.name, "Workspace not provided")
  local lopts = opts or {}
  local cmd = "workspace"
  local args = { "forget", workspace.name }
  M.cli(ctx, cmd, {
    args = args,
    on_exit = M.reload_or_error(ctx, table.concat(vim.list_extend({ cmd }, args), " "), {
      on_notify = lopts.on_notify,
      on_exit = function()
        local log_dirty_check = require("jiejie.log_dirty_check")
        log_dirty_check.dirty_mark_workspace(ctx.buf)
        log_dirty_check.do_dirty_check()
        emit_notify(lopts, "Workspace forgotten: " .. workspace.name, vim.log.levels.INFO)
      end,
    }),
  })
end

--- Run function on buffer
--- @param fn fun(bufnr: number) Function that's executed for every buffer that matches path
--- @param opts {directory: boolean, on_notify?: fun(msg: string, level: integer)} Options - if directory == true, interpret path as a directory and run function on all buffers that are inside this directory
--- @param path string Path name
local function run_on_buf(fn, opts, path)
  local lopts = opts or {}
  local result = true
  local dir_prefix = lopts.directory and (path:gsub("/$", "") .. "/") or nil
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(bufnr)
    local matches = (not lopts.directory and name == path) or (lopts.directory and (name == path or vim.startswith(name, dir_prefix)))
    if matches then
      local ok, err = pcall(fn, bufnr)
      if not ok then
        result = ok
        vim.schedule(function()
          emit_notify(lopts, err, vim.log.levels.ERROR)
        end)
      end
    end
  end
  return result
end

--- Remove a workspace (forgets it in jj and deletes its directory from disk)
--- @param ctx Context Context
--- @param workspace Workspace Workspace to remove
--- @param opts? {on_notify?: fun(msg: string, level: integer)}
--- @return boolean? ok, string? err
function M.workspace_remove(ctx, workspace, opts)
  assert(ctx, "Context not provided: ctx")
  assert(workspace and workspace.name, "Workspace not provided")
  local lopts = opts or {}
  if not workspace.root or workspace.root == "" then
    local err = "Unable to determine root path for workspace: " .. workspace.name
    emit_notify(lopts, err, vim.log.levels.ERROR)
    return false, err
  end
  if vim.fn.confirm("Remove workspace '" .. workspace.name .. "' and delete '" .. workspace.root .. "'?", "&Yes\n&No", 2) ~= 1 then
    return false
  end
  local res = run_on_buf(function(bufnr)
    if bufnr ~= -1 and vim.api.nvim_buf_is_loaded(bufnr) then
      vim.api.nvim_buf_delete(bufnr)
    end
  end, { directory = true, on_notify = lopts.on_notify }, workspace.root)
  if not res then
    local err = "Failed to unload open buffer(s) for '" .. workspace.root .. "'"
    emit_notify(lopts, err, vim.log.levels.ERROR)
    return false, err
  end
  local normalized_root = workspace.root:gsub("/$", "")
  local jiejie_prefix = "jiejie://" .. normalized_root .. "/"
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(bufnr) then
      local name = vim.api.nvim_buf_get_name(bufnr)
      local buf_root = vim.b[bufnr].jiejie_root
      if vim.startswith(name, jiejie_prefix) or (buf_root and buf_root:gsub("/$", "") == normalized_root) then
        vim.api.nvim_buf_delete(bufnr)
      end
    end
  end
  local cmd = "workspace"
  local args = { "remove", workspace.name }
  M.cli(ctx, cmd, {
    args = args,
    on_exit = M.reload_or_error(ctx, table.concat(vim.list_extend({ cmd }, args), " "), {
      on_notify = lopts.on_notify,
      on_exit = function()
        local log_dirty_check = require("jiejie.log_dirty_check")
        log_dirty_check.dirty_mark_workspace(ctx.buf)
        log_dirty_check.do_dirty_check()
        context.remove_context(normalized_root)
        emit_notify(lopts, "Workspace removed: " .. workspace.name, vim.log.levels.INFO)
      end,
    }),
  })
end

--- Rename the current workspace
--- @param ctx Context Context
--- @param new_name string New workspace name
--- @param opts? {on_notify?: fun(msg: string, level: integer)}
function M.workspace_rename(ctx, new_name, opts)
  assert(ctx, "Context not provided: ctx")
  assert(new_name and new_name ~= "", "New workspace name not provided")
  local lopts = opts or {}
  local trimmed = vim.trim(new_name)
  local cmd = "workspace"
  local args = { "rename", trimmed }
  M.cli(ctx, cmd, {
    args = args,
    on_exit = M.reload_or_error(ctx, table.concat(vim.list_extend({ cmd }, args), " "), {
      on_notify = lopts.on_notify,
      on_exit = function()
        local log_dirty_check = require("jiejie.log_dirty_check")
        log_dirty_check.dirty_mark_workspace(ctx.buf)
        log_dirty_check.do_dirty_check()
        emit_notify(lopts, "Workspace renamed: " .. trimmed, vim.log.levels.INFO)
      end,
    }),
  })
end

--- Switch to another workspace's status log buffer
--- @param ctx Context Current context
--- @param workspace Workspace Target workspace
--- @param opts? {on_notify?: fun(msg: string, level: integer)}
--- @return boolean? ok, string? err
function M.workspace_switch(ctx, workspace, opts)
  assert(ctx, "Context not provided: ctx")
  assert(workspace, "Workspace not provided")
  local lopts = opts or {}
  if not workspace.root or workspace.root == "" then
    local err = "Unable to determine root path for workspace: " .. workspace.name
    emit_notify(lopts, err, vim.log.levels.ERROR)
    return false, err
  end
  local normalized = vim.fn.fnamemodify(workspace.root, ":p"):gsub("/$", "")
  if vim.fn.isdirectory(normalized) ~= 1 then
    local err = "Workspace directory does not exist: " .. normalized
    emit_notify(lopts, err, vim.log.levels.ERROR)
    return false, err
  end
  local target_ctx = context.get_context(normalized)
  if not target_ctx then
    local err = "Unable to open workspace: " .. normalized
    emit_notify(lopts, err, vim.log.levels.ERROR)
    return false, err
  end
  M.show_log(target_ctx, { buffer_type = buffer.BUFFER_TYPE.LOG })
  return true
end

--- List git remotes (`jj git remote list`)
--- @param ctx Context
--- @param callback fun(remotes: {name: string, url: string}[])
--- @param opts? {on_notify?: fun(msg: string, level: integer)}
function M.remote_list(ctx, callback, opts)
  assert(ctx, "Context not provided: ctx")
  assert(callback, "Callback not provided: callback")
  local lopts = opts or {}
  jujutsu.cli(ctx, "git", {
    args = { "remote", "list" },
    on_exit = vim.schedule_wrap(function(out)
      if not out or out.code ~= 0 then
        emit_notify(lopts, "Failed to list remotes:\n" .. (out and out.stderr or ""), vim.log.levels.ERROR)
        return
      end
      local remotes = {}
      for _, line in ipairs(vim.split(out.stdout or "", "\n", { trimempty = true })) do
        local name, url = line:match("^(%S+)%s+(%S+)$")
        if name and url then
          table.insert(remotes, { name = name, url = url })
        end
      end
      callback(remotes)
    end),
  })
end

--- Add a git remote (`jj git remote add`)
--- @param ctx Context
--- @param name string Remote name
--- @param url string Remote URL
--- @param opts? {on_notify?: fun(msg: string, level: integer), on_exit?: fun()}
function M.remote_add(ctx, name, url, opts)
  assert(ctx, "Context not provided: ctx")
  assert(name and name ~= "", "Remote name not provided")
  assert(url and url ~= "", "Remote URL not provided")
  local lopts = opts or {}
  local cmd = "git"
  local args = { "remote", "add", vim.trim(name), vim.trim(url) }
  jujutsu.cli(ctx, cmd, {
    args = args,
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Added remote " .. vim.trim(name) .. " (" .. vim.trim(url) .. ")", vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Remove a git remote (`jj git remote remove`)
--- @param ctx Context
--- @param name string Remote name
--- @param opts? {on_notify?: fun(msg: string, level: integer), on_exit?: fun()}
function M.remote_remove(ctx, name, opts)
  assert(ctx, "Context not provided: ctx")
  assert(name and name ~= "", "Remote name not provided")
  local lopts = opts or {}
  local cmd = "git"
  local args = { "remote", "remove", name }
  jujutsu.cli(ctx, cmd, {
    args = args,
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Removed remote " .. name, vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Rename a git remote (`jj git remote rename`)
--- @param ctx Context
--- @param old_name string Existing remote name
--- @param new_name string New remote name
--- @param opts? {on_notify?: fun(msg: string, level: integer), on_exit?: fun()}
function M.remote_rename(ctx, old_name, new_name, opts)
  assert(ctx, "Context not provided: ctx")
  assert(old_name and old_name ~= "", "Old remote name not provided")
  assert(new_name and new_name ~= "", "New remote name not provided")
  local lopts = opts or {}
  local trimmed = vim.trim(new_name)
  local cmd = "git"
  local args = { "remote", "rename", old_name, trimmed }
  jujutsu.cli(ctx, cmd, {
    args = args,
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Renamed remote " .. old_name .. " to " .. trimmed, vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Set/update a git remote URL (`jj git remote set-url`)
--- @param ctx Context
--- @param name string Remote name
--- @param url string New remote URL
--- @param opts? {on_notify?: fun(msg: string, level: integer), on_exit?: fun()}
function M.remote_set_url(ctx, name, url, opts)
  assert(ctx, "Context not provided: ctx")
  assert(name and name ~= "", "Remote name not provided")
  assert(url and url ~= "", "Remote URL not provided")
  local lopts = opts or {}
  local trimmed = vim.trim(url)
  local cmd = "git"
  local args = { "remote", "set-url", name, trimmed }
  jujutsu.cli(ctx, cmd, {
    args = args,
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Updated URL for remote " .. name .. " to " .. trimmed, vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Abandon change
--- @param ctx Context context
--- @param change Change Change data
--- @param bookmark string Name of bookmark
--- @param opts? {force?: boolean, from?: boolean} Options
--- - force: Edit immutable change
--- - from: Move bookmark from revision
function M.bookmark_move(ctx, change, bookmark, opts)
  assert(ctx, "Context not provided: ctx")
  assert(change, "Change not provided: change")
  assert(bookmark and bookmark ~= "", "Bookmark not provided: bookmark")
  local lopts = opts or {}
  local cmd = "bookmark"
  local args = { "move", bookmark, "-t", M.get_change_id(change) }
  if lopts.from then
    table.insert(args, 2, "-f")
  end
  jujutsu.cli(ctx, cmd, {
    args = jujutsu.allow_backwards(args, { force = lopts.force }),
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Bookmark " .. bookmark .. " moved to change " .. M.get_change_id(change, true), vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Abandon one or more changes
--- @param ctx Context context
--- @param changes Change | Change[] Change(s) to abandon
--- @param opts? {force?: boolean} Options
--- - force Edit immutable change
function M.change_abandon(ctx, changes, opts)
  assert(ctx, "Context not provided: ctx")
  assert(changes, "Change not provided: changes")
  local lopts = opts or {}
  local change_list = changes.id and { changes } or changes
  local cmd = "abandon"
  local args = {}
  local short_ids = {}
  for _, ch in ipairs(change_list) do
    table.insert(args, M.get_change_id(ch))
    table.insert(short_ids, M.get_change_id(ch, true))
  end
  jujutsu.cli(ctx, cmd, {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Change(s) `" .. table.concat(short_ids, ", ") .. "` abandoned", vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Create new change
--- @param ctx Context context
--- @param opts? CliOpts | {force?: boolean, changes?: Change[], before?: Change[], after?: Change[], args?: string[]} Options
--- - force Edit immutable change
--- - change: Change data - can not be used in conjunction with before and after
--- - after: List of changes
--- - before: List of changes
--- - args: Additional arguments
function M.change_new(ctx, opts)
  local lopts = opts or {}
  local args = lopts.args or {}
  local cmd = "new"
  if lopts.before or lopts.after then
    for _, change in ipairs(lopts.before or {}) do
      table.insert(args, "-B")
      table.insert(args, M.get_change_id(change))
    end
    for _, change in ipairs(lopts.after or {}) do
      table.insert(args, "-A")
      table.insert(args, M.get_change_id(change))
    end
  else
    for _, change in ipairs(lopts.changes or { M.construct_dummy_change("@") }) do
      table.insert(args, M.get_change_id(change))
    end
  end
  jujutsu.cli(ctx, cmd, {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_exit = M.reload_or_error(ctx, table.concat(vim.list_extend({ cmd }, args), " "), lopts),
  })
end

--- Commit changes
--- @param ctx Context context
--- @param opts? {files?: string[]} Options
--- - files List of file names relative to the root of the repository
function M.change_commit(ctx, opts)
  assert(ctx, "Context not provided: ctx")
  local lopts = opts or {}
  local cmd = "commit"
  local args = lopts.files or {}
  start_dummy_editor(ctx, cmd, args, {
    on_notify = lopts.on_notify,
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Change commited", vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Split change interactively in a terminal
--- @param ctx Context context
--- @param src_change Change Source change
--- @param opts? {dst_change?: Change, files?: string[], force?: boolean} Options
--- - dst_change Destination change
--- - files List of file names relative to the root of the repository
--- - force Edit immutable change
function M.change_split(ctx, src_change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(src_change, "Change not provided: src_change")
  local lopts = opts or {}
  local args = vim.list_extend({ "-i", "-r", M.get_change_id(src_change) }, lopts.files or {})
  if notify_immutable(src_change, lopts) then
    return
  end
  local dst = "it's parent"
  if lopts.dst_change then
    args = vim.list_extend(args, { "-A", M.get_change_id(lopts.dst_change) })
    dst = M.get_change_id(lopts.dst_change, true)
    local children = M.get_adjacent_changes(ctx, lopts.dst_change, { children = true })
    for _, child in ipairs(children) do
      args = vim.list_extend(args, { "-B", M.get_change_id(child) })
    end
  end
  local cmd = "split"
  jujutsu.term(ctx, cmd, {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Split change " .. M.get_change_id(src_change) .. " into " .. dst, vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Run `jj fix` on change(s) (`-s`)
--- @param ctx Context context
--- @param changes Change|Change[] Change or list of changes
--- @param opts? {all_lines?: boolean, force?: boolean, on_exit?: fun()} Options
--- - all_lines Pass `--all-lines` to `jj fix`
--- - force Ignore immutability settings
function M.change_fix(ctx, changes, opts)
  assert(ctx, "Context not provided: ctx")
  assert(changes, "Change not provided: changes")
  local lopts = opts or {}
  local change_list = changes.id and { changes } or changes
  local args = {}
  local short_ids = {}
  for _, ch in ipairs(change_list) do
    if notify_immutable(ch, lopts) then
      return
    end
    table.insert(args, "-s")
    table.insert(args, M.get_change_id(ch))
    table.insert(short_ids, M.get_change_id(ch, true))
  end
  if lopts.all_lines then
    table.insert(args, "--all-lines")
  end
  M.cli(ctx, "fix", {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_notify = lopts.on_notify,
    on_exit = function()
      emit_notify(lopts, "Fixed change(s) " .. table.concat(short_ids, ", ") .. (lopts.all_lines and " (all lines)" or ""), vim.log.levels.INFO)
      if lopts.on_exit then
        lopts.on_exit()
      end
    end,
  })
end

--- Update author and author timestamp metadata for change(s) (`jj metaedit`)
--- @param ctx Context context
--- @param changes Change|Change[] Change or list of changes
--- @param opts? {force?: boolean, on_exit?: fun()} Options
--- - force Ignore immutability settings
function M.change_metaedit(ctx, changes, opts)
  assert(ctx, "Context not provided: ctx")
  assert(changes, "Change not provided: changes")
  local lopts = opts or {}
  local change_list = changes.id and { changes } or changes
  local args = { "--update-author", "--update-author-timestamp" }
  local short_ids = {}
  for _, ch in ipairs(change_list) do
    if notify_immutable(ch, lopts) then
      return
    end
    table.insert(args, M.get_change_id(ch))
    table.insert(short_ids, M.get_change_id(ch, true))
  end
  M.cli(ctx, "metaedit", {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_notify = lopts.on_notify,
    on_exit = function()
      emit_notify(lopts, "Updated metadata for change(s) " .. table.concat(short_ids, ", "), vim.log.levels.INFO)
      if lopts.on_exit then
        lopts.on_exit()
      end
    end,
  })
end

--- Cryptographically sign change(s) (`jj sign`)
--- @param ctx Context context
--- @param changes Change|Change[] Change or list of changes
--- @param opts? {force?: boolean, key?: string, on_exit?: fun(), on_notify?: fun(msg: string, level: integer)} Options
--- - force Ignore immutability settings
--- - key Optional signing key (`--key`)
function M.change_sign(ctx, changes, opts)
  assert(ctx, "Context not provided: ctx")
  assert(changes, "Change not provided: changes")
  local lopts = opts or {}
  local change_list = changes.id and { changes } or changes
  local args = {}
  local short_ids = {}
  for _, ch in ipairs(change_list) do
    if notify_immutable(ch, lopts) then
      return
    end
    table.insert(args, "-r")
    table.insert(args, M.get_change_id(ch))
    table.insert(short_ids, M.get_change_id(ch, true))
  end
  if lopts.key and lopts.key ~= "" then
    table.insert(args, "--key")
    table.insert(args, lopts.key)
  end
  M.cli(ctx, "sign", {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_notify = lopts.on_notify,
    on_exit = function()
      require("jiejie.log_dirty_check").reload_affected(ctx.root)
      emit_notify(lopts, "Signed change(s) " .. table.concat(short_ids, ", "), vim.log.levels.INFO)
      if lopts.on_exit then
        lopts.on_exit()
      end
    end,
  })
end

--- Drop cryptographic signatures from change(s) (`jj unsign`)
--- @param ctx Context context
--- @param changes Change|Change[] Change or list of changes
--- @param opts? {force?: boolean, on_exit?: fun(), on_notify?: fun(msg: string, level: integer)} Options
--- - force Ignore immutability settings
function M.change_unsign(ctx, changes, opts)
  assert(ctx, "Context not provided: ctx")
  assert(changes, "Change not provided: changes")
  local lopts = opts or {}
  local change_list = changes.id and { changes } or changes
  local args = {}
  local short_ids = {}
  for _, ch in ipairs(change_list) do
    if notify_immutable(ch, lopts) then
      return
    end
    table.insert(args, "-r")
    table.insert(args, M.get_change_id(ch))
    table.insert(short_ids, M.get_change_id(ch, true))
  end
  M.cli(ctx, "unsign", {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_notify = lopts.on_notify,
    on_exit = function()
      require("jiejie.log_dirty_check").reload_affected(ctx.root)
      emit_notify(lopts, "Unsigned change(s) " .. table.concat(short_ids, ", "), vim.log.levels.INFO)
      if lopts.on_exit then
        lopts.on_exit()
      end
    end,
  })
end

--- Absorb changes into ancestor commits
--- @param ctx Context context
--- @param src_change Change Source change
--- @param opts? {dst_changes?: Change[], files?: string[], force?: boolean, on_exit?: fun()} Options
--- - dst_changes Target changes / revsets to absorb into (`-t`)
--- - files Files to restrict absorb to
--- - force Ignore immutability settings
function M.change_absorb(ctx, src_change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(src_change, "Change not provided: src_change")
  local lopts = opts or {}
  if notify_immutable(src_change, lopts) then
    return
  end
  local args = { "-f", M.get_change_id(src_change) }
  local dst_short_ids = {}
  if lopts.dst_changes and #lopts.dst_changes > 0 then
    for _, c in ipairs(lopts.dst_changes) do
      table.insert(args, "-t")
      table.insert(args, M.get_change_id(c))
      table.insert(dst_short_ids, M.get_change_id(c, true))
    end
  end
  if lopts.files and #lopts.files > 0 then
    vim.list_extend(args, lopts.files)
  end
  M.cli(ctx, "absorb", {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_notify = lopts.on_notify,
    on_exit = function()
      local msg = "Absorbed change " .. M.get_change_id(src_change, true)
      if #dst_short_ids > 0 then
        msg = msg .. " into " .. table.concat(dst_short_ids, ", ")
      end
      emit_notify(lopts, msg, vim.log.levels.INFO)
      if lopts.on_exit then
        lopts.on_exit()
      end
    end,
  })
end

--- Squash changes
--- @param ctx Context context
--- @param src_change Change Source change
--- @param opts? {dst_change?: Change, files?: string[], interactive?: boolean, force?: boolean} Options
--- - interactive Start interactive commit
--- - dst_change Destination change
--- - files List of file names relative to the root of the repository
--- - force Edit immutable change
function M.change_squash(ctx, src_change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(src_change, "Change not provided: src_change")
  local lopts = opts or {}
  local args = vim.list_extend({ lopts.dst_change and "-f" or "-r", M.get_change_id(src_change) }, lopts.files or {})
  if notify_immutable(src_change, lopts) then
    return
  end
  if lopts.interactive then
    table.insert(args, "-i")
  end
  local dst = "it's parent"
  if lopts.dst_change then
    args = vim.list_extend(args, { "-t", M.get_change_id(lopts.dst_change) })
    dst = M.get_change_id(lopts.dst_change, true)
  end
  local cmd = "squash"
  if lopts.interactive then
    jujutsu.term(ctx, cmd, {
      args = jujutsu.ignore_immutable(args, { force = lopts.force }),
      on_exit = M.reload_or_error(
        ctx,
        table.concat(vim.list_extend({ cmd }, args), " "),
        vim.tbl_extend("force", lopts, {
          on_exit = function()
            emit_notify(lopts, "Squashed change " .. M.get_change_id(src_change) .. " into " .. dst, vim.log.levels.INFO)
            if lopts.on_exit then
              lopts.on_exit()
            end
          end,
        })
      ),
    })
  else
    start_dummy_editor(ctx, cmd, args, {
      force = lopts.force,
      on_notify = lopts.on_notify,
      on_exit = M.reload_or_error(
        ctx,
        table.concat(vim.list_extend({ cmd }, args), " "),
        vim.tbl_extend("force", lopts, {
          on_exit = function()
            emit_notify(lopts, "Squashed change " .. M.get_change_id(src_change) .. " into " .. dst, vim.log.levels.INFO)
            if lopts.on_exit then
              lopts.on_exit()
            end
          end,
        })
      ),
    })
  end
end

--- Edit change
--- @param ctx Context context
--- @param change Change current change
--- @param opts? {force?: boolean, on_notify?: fun(msg: string, level: integer)} Options
--- - force Edit immutable change
function M.change_edit(ctx, change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(change, "Change not provided: change")
  local lopts = opts or {}
  if change.current_working_copy then
    emit_notify(lopts, "Already editing change `" .. M.get_change_id(change, true) .. "`", vim.log.levels.INFO)
    return
  end
  if notify_immutable(change, lopts) then
    return
  end
  local cmd = "edit"
  local args = { M.get_change_id(change) }
  jujutsu.cli(ctx, cmd, {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Editing change " .. M.get_change_id(change, true), vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Describe change
--- @param ctx Context context
--- @param change Change Change data
--- @param opts? {force?: boolean, firstline?: boolean} Options
--- - force: Edit immutable change
--- - firstline: Edit just the first line
--- @return boolean?
function M.change_describe(ctx, change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(change, "Change not provided: change")
  local lopts = opts or {}
  if notify_immutable(change, lopts) then
    return
  end
  -- get current description
  local cmd_log = "log"
  local args = { "--no-graph", "-r", M.get_change_id(change), "-T", "description" }
  local res = jujutsu.cli(ctx, cmd_log, { args = args })
  if not res then
    return false
  end
  local data = vim.trim(res.stdout)
  local current_description = vim.split(data, "\n")
  -- edit description
  if lopts.firstline then
    vim.schedule(function()
      vim.ui.input({
        prompt = "Describe change (" .. M.get_change_id(change, true) .. "): ",
        default = current_description[1],
      }, function(input)
        if input == nil then
          return
        end
        local new_description = vim.list_extend({ vim.trim(input) }, vim.list_slice(current_description, 2, #current_description))
        local cmd = "describe"
        local desc_args = jujutsu.ignore_immutable({
          "-r",
          M.get_change_id(change),
          "--stdin",
          "--quiet",
        }, { force = lopts.force })
        jujutsu.cli(ctx, cmd, {
          args = desc_args,
          sys_opts = {
            stdin = new_description,
          },
          on_exit = M.reload_or_error(
            ctx,
            table.concat(vim.list_extend({ cmd }, desc_args), " "),
            vim.tbl_extend("force", lopts, {
              on_exit = function()
                emit_notify(lopts, "Described change " .. M.get_change_id(change, true), vim.log.levels.INFO)
                if lopts.on_exit then
                  lopts.on_exit()
                end
              end,
            })
          ),
        })
      end)
    end)
    return true
  end
  start_dummy_editor(ctx, "describe", { M.get_change_id(change) }, { force = lopts.force, on_notify = lopts.on_notify })
  return true
end

--- Revert one or more changes
--- @param ctx Context context
--- @param changes Change | Change[] Change(s) to revert
--- @param opts? {force?: boolean} Options
--- - force Edit immutable change
--- @return boolean?
function M.change_revert(ctx, changes, opts)
  assert(ctx, "Context not provided: ctx")
  assert(changes, "Change not provided: changes")
  local lopts = opts or {}
  local change_list = changes.id and { changes } or changes
  local cmd = "revert"
  local args = {}
  local short_ids = {}
  for _, ch in ipairs(change_list) do
    table.insert(args, "-r")
    table.insert(args, M.get_change_id(ch))
    table.insert(short_ids, M.get_change_id(ch, true))
  end
  vim.list_extend(args, { "-d", "@" })
  jujutsu.cli(ctx, cmd, {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Reverted change(s) " .. table.concat(short_ids, ", "), vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
  return true
end

local NON_TARGET_FILETYPES = {
  jiejie = true,
  jiejie_oplog = true,
  jiejie_evolog = true,
  jiejie_annotate = true,
  qf = true,
}

local function is_target_edit_win(winid)
  if not winid or not vim.api.nvim_win_is_valid(winid) then
    return false
  end
  if vim.wo[winid].previewwindow then
    return false
  end
  local cfg = vim.api.nvim_win_get_config(winid)
  if cfg and cfg.relative and cfg.relative ~= "" then
    return false
  end
  local buf = vim.api.nvim_win_get_buf(winid)
  if NON_TARGET_FILETYPES[vim.bo[buf].filetype] then
    return false
  end
  return true
end

--- Focus the next best non-log, non-preview window in the current tabpage,
--- or create a new split window if none exists.
--- @return number winid Focused target window ID
function M.focus_non_log_win()
  local origin_win = vim.api.nvim_get_current_win()
  vim.cmd.wincmd("p")
  local prev_win = vim.api.nvim_get_current_win()
  if prev_win ~= origin_win and is_target_edit_win(prev_win) then
    return prev_win
  end
  for _, candidate in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if candidate ~= origin_win and is_target_edit_win(candidate) then
      vim.api.nvim_tabpage_set_win(0, candidate)
      return candidate
    end
  end
  vim.api.nvim_tabpage_set_win(0, origin_win)
  vim.cmd.new()
  return vim.api.nvim_get_current_win()
end

--- Edit file or jiejie object
--- @param ctx Context context
--- @param file? string File name
--- @param change Change Change to edit file at
--- @param opts? {previous_win?: boolean, edit_cmd?: fun(filename: string), hunk?: Hunk, callback?: fun(winid: number), is_oprev?: boolean}
--- - previous_win: Navigate to previous window or split a new window before edting file, when current buffer is the log buffer
--- - edit_cmd: Function that's called for editing file
--- - callback: Callback function that's executed once the object has been opened in a buffer
--- @return boolean?
function M.object_edit(ctx, file, change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(change, "Change not provided: change")
  local lopts = opts or {}
  local edit_cmd = lopts.edit_cmd or vim.cmd.e
  local filename = parsers.join_url({
    root = ctx.root,
    revision = change.current_working_copy and "@" or M.get_change_id(change),
    path = file,
    workspace = ctx.workspace or "default",
    is_oprev = lopts.is_oprev,
  })
  local bufid = vim.api.nvim_get_current_buf()
  local winid_new
  if lopts.previous_win and bufid == ctx.buf then
    winid_new = M.focus_non_log_win()
  end
  -- It would be great if +cmd could be passed to the edit command to make vim position the cursor. However, it seems
  -- like this isn't implemented by vim.cmd
  -- local args = {}
  -- if lopts.hunk then
  --   local cursor_line = lopts.hunk.end_line + lopts.hunk.cursor_offset
  --   args = vim.list_extend(args, { "+" .. cursor_line })
  -- end
  -- args = vim.list_extend(args, { filename })
  -- edit_cmd({ args = args })
  edit_cmd(vim.fn.fnameescape(filename))
  winid_new = vim.api.nvim_get_current_win()
  if lopts.hunk then
    -- When hunk is set, the cursor needs to be positioned relatively on the exact line from the hunk
    -- Due to the use of BufReadCmd for Jiejie file, we're not able to set the cursor position here - the file just
    -- hasn't loaded yet. Therefore, create a temporary autocommand that will do the job
    local _bufid = vim.api.nvim_get_current_buf()
    ---@diagnostic disable-next-line: param-type-mismatch
    local cursor_line = lopts.hunk.end_line + lopts.hunk.cursor_offset
    -- local lines = #(vim.fn.getbufline(_bufid, 1, "$"))
    -- if lines >= cursor_line then
    if not vim.startswith(filename, "jiejie://") then
      M.set_cursor(0, { cursor_line, 0 })
      if lopts.callback then
        lopts.callback(winid_new)
      end
    else
      local id
      id = vim.api.nvim_create_autocmd("BufReadPost", {
        buffer = _bufid,
        callback = function()
          vim.api.nvim_del_autocmd(id)
          M.set_cursor(0, { cursor_line, 0 })
          if lopts.callback then
            lopts.callback(winid_new)
          end
        end,
      })
    end
  else
    if lopts.callback then
      lopts.callback(winid_new)
    end
  end
  return true
end

--- Read jiejie object contents into the current buffer
--- @param ctx Context context
--- @param file string File name relative to repository root
--- @param change Change Change to read file from
--- @param opts? {buf?: number, start_line?: number, end_line?: number, callback?: fun()} Options
--- - buf: Target buffer (defaults to current buffer)
--- - start_line: 0-indexed start line for replacement (defaults to 0)
--- - end_line: 0-indexed exclusive end line for replacement (defaults to -1)
--- - callback: Callback function executed after buffer is updated
--- @return boolean? ok, string? err
function M.object_read(ctx, file, change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(file, "File not provided: file")
  assert(change, "Change not provided: change")
  local lopts = opts or {}
  local buf = lopts.buf or vim.api.nvim_get_current_buf()
  if not vim.bo[buf].modifiable then
    local err = "E21: Cannot make changes, 'modifiable' is off"
    emit_notify(lopts, err, vim.log.levels.ERROR)
    return false, err
  end
  local rev = change.current_working_copy and "@" or M.get_change_id(change)
  local res, cli_err = jujutsu.cli(ctx, "file", {
    args = { "show", "-r", rev, file },
    notify_on_failure = true,
  })
  if not res or res.code ~= 0 then
    return false, cli_err or (res and res.stderr)
  end
  local data = vim.split(res.stdout, "\n", { plain = true })
  if #data > 0 and data[#data] == "" then
    table.remove(data)
  end
  local start_line = lopts.start_line or 0
  local end_line = lopts.end_line or -1
  vim.api.nvim_buf_set_lines(buf, start_line, end_line, false, data)
  if lopts.callback then
    lopts.callback()
  end
  return true
end

--- Restore one or more files to the given change
--- @param ctx Context context
--- @param files ModifiedFile | ModifiedFile[] File(s) to restore
--- @param change Change Change to restore file(s) to
--- @param opts? {force?: boolean} Options
--- - force Change immutable
function M.file_restore(ctx, files, change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(files, "File not provided: files")
  assert(change, "Change not provided: change")
  local lopts = opts or {}
  local file_list = files.filename and { files } or files
  local cmd = "restore"
  local args = { "-f", M.get_change_id(change) }
  local names = {}
  for _, f in ipairs(file_list) do
    table.insert(args, f.filename)
    table.insert(names, f.filename)
  end
  jujutsu.cli(ctx, cmd, {
    args = jujutsu.ignore_immutable(args, { force = lopts.force }),
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Restored " .. table.concat(names, ", ") .. " to change " .. M.get_change_id(change, true), vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Restore operation
--- @param ctx Context context
--- @param change OperationChange Change to restore repository to
--- @param opts? {on_notify?: fun(msg: string, level: integer)}
function M.operation_restore(ctx, change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(change, "Change not provided: change")
  local lopts = opts or {}
  local cmd = "operation"
  local args = { "restore", change.id }
  jujutsu.cli(ctx, cmd, {
    args = jujutsu.ignore_immutable(args),
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, args), " "),
      vim.tbl_extend("force", lopts, {
        on_exit = function()
          emit_notify(lopts, "Restored operation " .. change.id, vim.log.levels.INFO)
          if lopts.on_exit then
            lopts.on_exit()
          end
        end,
      })
    ),
  })
end

--- Open log window
--- @param ctx Context context
--- @param callback fun(ctx: Context?) Asynchronous callback
--- @param opts? {on_notify?: fun(msg: string, level: integer), allow_background?: boolean}
--- @return boolean?
function M.reload(ctx, callback, opts)
  assert(ctx, "Context not provided: ctx")
  local lopts = opts or {}
  if not lopts.allow_background and vim.api.nvim_get_current_buf() ~= ctx.buf then
    callback(nil)
    return
  end
  if not ctx.buf or not vim.api.nvim_buf_is_valid(ctx.buf) then
    callback(nil)
    return
  end
  local ft = vim.bo[ctx.buf].filetype
  if ft == "jiejie" then
    require("jiejie.log").load(ctx, callback)
  elseif ft == "jiejie_oplog" then
    require("jiejie.oplog").load(ctx, callback)
  elseif ft == "jiejie_evolog" then
    local filename = vim.api.nvim_buf_get_name(ctx.buf)
    local url, url_err = parsers.parse_url(filename)
    if url and url.revision then
      require("jiejie.evolog").load(ctx, url.revision, callback)
    else
      local err = url_err or ("Error identifying change ID in filename " .. filename)
      emit_notify(lopts, err, vim.log.levels.ERROR)
      callback(nil)
      return nil, err
    end
  end
  return true
end

--- Adjust the displayed number of revisions
--- @param ctx Context context
--- @param opts? {adjustment?: number} Options
--- - adjustment Adjust the number of displayed log revisions by this amount
function M.log_revisions_adjust(ctx, opts)
  assert(ctx, "Context not provided: ctx")
  local lopts = opts or {}
  local log_revisions = (ctx.log_revisions or config.get().log_revisions) + lopts.adjustment
  ctx.log_revisions = log_revisions > 0 and log_revisions or 1
  context.set_context(ctx)
  local log_dirty_check = require("jiejie.log_dirty_check")
  log_dirty_check.dirty_mark_content(ctx.buf)
  log_dirty_check.do_dirty_check()
end

--- @class RepositoryPath
--- @field path string File name relative to the repository root
--- @field change Change Revision that represents this file

--- @enum SplitDirection Determine the split direction
M.SPLIT_DIRECTION = {
  default = 2 ^ 0,
  horizontal = 2 ^ 1,
  vertical = 2 ^ 2,
  tab = 2 ^ 3,
}

M.SPLIT_DIRECTION_FN = {
  [2 ^ 0] = vim.cmd.e,
  [2 ^ 1] = vim.cmd.sp,
  [2 ^ 2] = vim.cmd.vs,
  [2 ^ 3] = vim.cmd.tabe,
}

--- Diff split opens the repository paths for comparison
--- @param ctx Context context
--- @param files RepositoryPath[] File to diff
--- @param opts? {split_direction?: SplitDirection, previous_win?: boolean, open_first_file?: boolean} Options
--- - split_direction: Split direction
--- - previous_win: Navigate to previous window or split a new window before edting file, when current buffer is the log buffer
--- - open_first_file: If true, also open the first provided file. If false, the currently edited file is used assumed to be the first file in the list
function M.diff_split(ctx, files, opts)
  assert(ctx, "Context not provided: ctx")
  assert(files, "File not provided: file")
  local lopts = opts or {}
  -- disable all diffs for all windows in the current tab since a new diff is going to be opened
  vim.cmd.diffoff({ bang = true })
  log_diff.diff_close(ctx)
  local diffthis = function(winid)
    if not winid then
      return
    end
    local winnr = vim.api.nvim_win_get_number(winid)
    vim.cmd.windo({ range = { winnr }, args = { "diffthis" } })
    log_diff.setup_diff_mappings(vim.api.nvim_win_get_buf(winid), ctx)
    log_diff.diff_mark(ctx, { winid = winid })
  end
  if not lopts.open_first_file then
    -- we're not opening a file, therefore put the current file in diff mode
    diffthis(vim.api.nvim_get_current_win())
  end
  local first_file_winid
  for idx, file in ipairs(files) do
    if idx > 1 or lopts.open_first_file then
      -- Default split method is:
      -- - the first file is opened in the previous window or in a horizontal split
      -- - the second file is opened in a horizontal split
      -- - the following files arge opened in vertical splits from to the second file
      local edit_cmd = idx == 1 and lopts.previous_win and (vim.cmd.e or vim.cmd.sp) or idx == 2 and vim.cmd.sp or vim.cmd.vs
      if idx > 1 or not lopts.previous_win then
        edit_cmd = lopts.split_direction and M.SPLIT_DIRECTION_FN[lopts.split_direction] or edit_cmd
      end
      M.object_edit(ctx, file.path, file.change, { callback = diffthis, edit_cmd = edit_cmd, previous_win = idx == 1 and lopts.previous_win })
      if idx == 1 then
        first_file_winid = vim.api.nvim_get_current_win()
      end
    else
      first_file_winid = vim.api.nvim_get_current_win()
    end
  end
  if first_file_winid then
    vim.api.nvim_set_current_win(first_file_winid)
  end
end

--- Command executes jj commands, returns exit code
--- @param ctx Context context
--- @param cmd string List of CLI arguments
--- @param opts? {on_exit?: fun(out: vim.SystemCompleted), args: string[]} Options
--- - on_exit Callback function is executed in a scheduled context
--- - args string[] List of CLI arguments
--- @return table
function M.cli(ctx, cmd, opts)
  assert(ctx, "Context not provided: ctx")
  assert(cmd, "Command not provided: cmd")
  local lopts = opts or {}
  lopts.args = lopts.args or {}
  local output = ""
  local output_collector = function(_, data)
    if data then
      output = output .. "\n" .. data
    end
  end
  return jujutsu.cli(ctx, cmd, {
    args = lopts.args,
    sys_opts = {
      stdout = output_collector,
      stderr = output_collector,
    },
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, lopts.args), " "),
      vim.tbl_extend("keep", lopts, {
        on_exit = vim.schedule_wrap(function()
          emit_notify(lopts, output, vim.log.levels.INFO)
        end),
      })
    ),
  })
end

--- Command executes any commands, returns exit code
--- @param ctx Context context
--- @param cmd string List of CLI arguments
--- @param opts? {on_exit?: fun(out: vim.SystemCompleted), on_notify?: fun(msg: string, level: integer), args: string[]} Options
--- - on_exit Callback function is executed in a scheduled context
--- - args string[] List of CLI arguments
--- @return table?
function M.exec(ctx, cmd, opts)
  assert(ctx, "Context not provided: ctx")
  assert(cmd, "Command not provided: cmd")
  local lopts = opts or {}
  lopts.args = lopts.args or {}
  local output = ""
  local output_collector = function(_, data)
    if data then
      output = output .. "\n" .. data
    end
  end
  return system.exec(ctx, cmd, {
    args = lopts.args,
    sys_opts = {
      stdout = output_collector,
      stderr = output_collector,
    },
    on_exit = M.reload_or_error(
      ctx,
      table.concat(vim.list_extend({ cmd }, lopts.args), " "),
      vim.tbl_extend("keep", lopts, {
        on_exit = vim.schedule_wrap(function()
          emit_notify(lopts, output, vim.log.levels.INFO)
        end),
      })
    ),
  })
end

--- Load history into quickfix or location list
--- @param ctx Context context
--- @param src_change Change Source change
--- @param opts? {on_exit?: fun(out: vim.SystemCompleted), file?: JiejieURL, jump?: boolean, location_list?: boolean} Options
--- - on_exit Callback function is executed in a scheduled context
--- - file ModifiedFile File name to limit the history retrieval to
--- - jump boolean Jump to the first entry found
--- - location_list boolean If true, load history into location list instead of the quickfix list
function M.load_history(ctx, src_change, opts)
  assert(ctx, "Context not provided: ctx")
  assert(src_change, "Command not provided: src_change")
  local lopts = opts or {}
  local log = require("jiejie.log")
  local cmd = "log"
  local args = {
    -- "-n",
    -- tostring(ctx.log_revisions or config.get().log_revisions),
    "-T",
    log.template,
    "-r",
    "::" .. M.get_change_id(src_change),
  }
  if lopts.file then
    args = vim.list_extend(args, { lopts.file.path })
  end
  jujutsu.cli(ctx, cmd, {
    args = args,
    on_exit = vim.schedule_wrap(function(out)
      if out.code ~= 0 then
        emit_notify(lopts, "Error getting change history:\n" .. (out.stderr or ""), vim.log.levels.ERROR)
        return
      end
      local data = vim.split(out.stdout, "\n")
      local change_list = {}
      for _, line in ipairs(data) do
        local change = parsers.parse_change(line, 23)
        if change then
          local filename = parsers.join_url({
            root = ctx.root,
            revision = change.id,
            workspace = ctx.workspace or "default",
            path = lopts.file and lopts.file.path,
            -- current_working_copy = change.current_working_copy, INFO: ensure that only proper jiejie objects are opened
          })
          local bufnr = vim.fn.bufadd(filename)
          change_list = vim.list_extend(change_list, {
            {
              module = M.get_change_id(change, true) .. (lopts.file and (":" .. lopts.file.path) or ""),
              bufnr = bufnr,
              text = change.description_first_line,
              valid = 1,
            },
          })
        end
      end
      if #change_list > 0 then
        if lopts.location_list then
          vim.fn.setloclist(0, change_list)
          vim.cmd.lopen()
          if lopts.jump then
            vim.cmd.ll()
          end
        else
          vim.fn.setqflist(change_list)
          vim.cmd.copen()
          if lopts.jump then
            vim.cmd.cc()
          end
        end
      end
    end),
  })
end

return M
