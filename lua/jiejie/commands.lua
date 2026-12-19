local context = require("jiejie.context")
local jujutsu = require("jiejie.jujutsu")
local parsers = require("jiejie.parsers")
local annotate = require("jiejie.annotate")
local browse = require("jiejie.browse")
local conflicts = require("jiejie.conflicts")
local api = require("jiejie.api")
local buffer = require("jiejie.buffer")
local log_view = require("jiejie.log_view")
local log_dirty_check = require("jiejie.log_dirty_check")

--- Helper command to retrieve a file object from a parameter
local getFile = function(filename)
  local file = {}
  file.filename = vim.fn.fnamemodify(filename, ":p")
  if vim.startswith(file.filename, "jiejie://") then
    local url = parsers.parse_url(file.filename)
    assert(url, "Unknown URL: " .. file.filename)
    assert(url.path, "Path not specified in URL: " .. file.filename)
    file.path = url.path
    file.change_id = url.revision
    file.root = url.root
  else
    local directory = vim.fn.fnamemodify(file.filename, ":h")
    file.root = jujutsu.get_root(directory)
    assert(file.filename and file.root and vim.startswith(file.filename, file.root), "Unable to determine Jujutsu root directory for. File: " .. file.filename)
    file.path = vim.fn.trim(vim.fn.strpart(file.filename, #file.root), "/", 1)
  end
  return file
end

--- Commands
local M = {}

local commands = {
  --- @param ctx Context context
  --- @param args string[] Arguments for command
  --- @param opts? {force?: boolean, vertical?: boolean} Options
  log = function(ctx, cmd, args, opts)
    local lopts = opts or {}
    if #args >= 1 then
      ---@diagnostic disable-next-line: missing-fields ingore missing fields, because they're not used
      local files = {}
      for _, fname in ipairs(args) do
        local file = getFile(fname)
        if file then
          table.insert(files, file)
        else
          vim.notify("Ignoring unknown file or directory: " .. fname, vim.log.levels.WARN)
        end
      end
      if #files > 0 then
        local current_view = log_view.get_log_view_current(ctx.buf)
        local revset = current_view and (current_view.revset or "::") or "::@"
        local basenames = {}
        for _, f in ipairs(files) do
          table.insert(basenames, vim.fs.basename(f.path))
        end
        local description = table.concat(basenames, "_") or "::@"
        local paths = {}
        for _, f in ipairs(files) do
          table.insert(paths, f.path)
        end
        local view = {
          id = table.concat(paths, "_"),
          revset = revset,
          paths = paths,
          description = description,
        }
        log_view.add_dynamic_view(view)
        local au_id
        -- Setting view indirectly, because we can't pass view as an argument to show_log
        local set_view = function()
          if au_id then
            vim.api.nvim_del_autocmd(au_id)
          end
          if ctx.buf == nil then
            ctx.buf = vim.fn.bufnr()
          end
          log_view.set_log_view(ctx.buf, view)
          log_dirty_check.dirty_mark_content(ctx.buf)
          log_dirty_check.do_dirty_check()
        end
        if ctx.buf ~= nil then
          set_view()
        else
          au_id = vim.api.nvim_create_autocmd("User", {
            pattern = "JiejieLogLoaded",
            callback = set_view,
          })
        end
      else
        vim.notify("Failed to load file's change history: " .. args[1], vim.log.levels.ERROR)
      end
    end
    local largs = args or {}
    if lopts.force and #largs == 0 then
      api.toggle_log(ctx, { vertical = lopts.vertical, buffer_type = buffer.BUFFER_TYPE.LOG })
      return
    end
    api.show_log(ctx, { vertical = lopts.vertical, buffer_type = buffer.BUFFER_TYPE.LOG })
  end,

  --- @param ctx Context context
  --- @param args string[] Arguments for command
  --- @param opts? {force?: boolean, vertical?: boolean} Options
  oplog = function(ctx, cmd, args, opts)
    local lopts = opts or {}
    if lopts.force then
      api.toggle_log(ctx, { vertical = lopts.vertical, buffer_type = buffer.BUFFER_TYPE.OPLOG })
      return
    end
    api.show_log(ctx, { vertical = lopts.vertical, buffer_type = buffer.BUFFER_TYPE.OPLOG })
  end,

  --- @param ctx Context context
  --- @param args string[] Arguments for command
  --- @param opts? {force?: boolean, vertical?: boolean} Options
  evolog = function(ctx, cmd, args, opts)
    local lopts = opts or {}
    local largs = args or {}
    local change = #largs > 0 and api.construct_dummy_change(largs[1]) or api.construct_dummy_change("@")
    if lopts.force then
      api.toggle_log(ctx, { vertical = lopts.vertical, buffer_type = buffer.BUFFER_TYPE.EVOLOG, change = change })
      return
    end
    api.show_log(ctx, { vertical = lopts.vertical, buffer_type = buffer.BUFFER_TYPE.EVOLOG, change = change })
  end,

  --- @param ctx Context context
  --- @param args string[] Arguments for command
  --- @param opts? {force?: boolean, vertical?: boolean} Options
  toggle = function(ctx, cmd, args, opts)
    local lopts = opts or {}
    local largs = args or {}
    local target = largs[1] or "log"
    if target == "oplog" then
      api.toggle_log(ctx, { vertical = lopts.vertical, buffer_type = buffer.BUFFER_TYPE.OPLOG })
    elseif target == "evolog" then
      local change = largs[2] and api.construct_dummy_change(largs[2]) or api.construct_dummy_change("@")
      api.toggle_log(ctx, { vertical = lopts.vertical, buffer_type = buffer.BUFFER_TYPE.EVOLOG, change = change })
    else
      api.toggle_log(ctx, { vertical = lopts.vertical, buffer_type = buffer.BUFFER_TYPE.LOG })
    end
  end,

  --- @param ctx Context context
  --- @param args string[] Arguments for command
  --- @param opts? {force?: boolean, vertical?: boolean} Options
  annotate = function(ctx, cmd, args, opts)
    local largs = args or {}
    local file = getFile(vim.fn.expand("%"))
    local file_ctx = context.get_context(file.root) or ctx
    local revision = #largs > 0 and largs[1] or file.change_id
    annotate.open(file_ctx, file.path, { revision = revision })
  end,

  --- @param ctx Context context
  --- @param args string[] Arguments for command
  --- @param opts? {force?: boolean, vertical?: boolean} Options
  blame = function(ctx, cmd, args, opts)
    local largs = args or {}
    local file = getFile(vim.fn.expand("%"))
    local file_ctx = context.get_context(file.root) or ctx
    local revision = #largs > 0 and largs[1] or file.change_id
    annotate.open(file_ctx, file.path, { revision = revision })
  end,

  --- @param ctx Context context
  --- @param args string[] Arguments for command
  --- @param opts? {force?: boolean, vertical?: boolean, line1?: integer, line2?: integer, range?: integer} Options
  browse = function(ctx, cmd, args, opts)
    local lopts = opts or {}
    local largs = args or {}
    browse.open(ctx, {
      object = largs[1],
      line1 = lopts.range and lopts.range > 0 and lopts.line1 or nil,
      line2 = lopts.range and lopts.range == 2 and lopts.line2 or nil,
      copy = lopts.force,
    })
  end,

  --- @param ctx Context context
  --- @param args string[] Arguments for command
  --- @param opts? {force?: boolean} Options
  pr = function(ctx, cmd, args, opts)
    local lopts = opts or {}
    local largs = args or {}
    local sub = largs[1]
    if sub == "checkout" or sub == "co" then
      assert(largs[2] and largs[2] ~= "", "Usage: :Jpr checkout <id> [remote]")
      browse.checkout_pr(ctx, largs[2], { remote = largs[3], edit = lopts.force })
    elseif sub and sub:match("^#?%d+$") then
      browse.checkout_pr(ctx, sub, { remote = largs[2], edit = lopts.force })
    elseif sub == "new" or sub == "create" then
      browse.open_pr(ctx, { revision = largs[2], copy = lopts.force })
    else
      browse.open_pr(ctx, { revision = sub, copy = lopts.force })
    end
  end,

  --- @param ctx Context context
  --- @param args string[] Arguments for command
  --- @param opts? {force?: boolean, vertical?: boolean} Options
  default = function(ctx, cmd, args, opts)
    local lopts = opts or {}
    api.cli(ctx, cmd, { args = jujutsu.ignore_immutable(args, { force = lopts.force }), on_notify = vim.notify })
  end,
}

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jj(args)
  local ctx = context.get_context()
  assert(ctx, "Working directory does not belong to a Jujutsu repository")
  local cmd = #args.fargs > 0 and args.fargs[1] or "log"
  local command = commands[cmd]
  if not command then
    command = commands.default
  end
  command(ctx, cmd, #args.fargs > 1 and vim.list_slice(args.fargs, 2) or {}, {
    vertical = args.smods.vertical,
    force = args.bang,
    range = args.range,
    line1 = args.line1,
    line2 = args.line2,
  })
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jedit(args)
  local object = {}
  if #args.fargs > 0 then
    object = parsers.parse_object(args.fargs[1]) or {}
  end
  object.filename = vim.fn.fnamemodify(object.filename and object.filename ~= "" and object.filename or vim.fn.expand("%"), ":p")
  local root
  if vim.startswith(object.filename, "jiejie://") then
    -- special handling for calling Jedit on a file name that is a jiejie URL
    local url = parsers.parse_url(object.filename)
    if not url then
      error("Unknown URL: " .. object.filename)
    end
    object.filename = vim.fs.joinpath(url.root, url.path)
  else
    local directory = vim.fn.fnamemodify(object.filename, ":h")
    root = jujutsu.get_root(directory)
  end
  local ctx = context.get_context(root)
  assert(ctx, "Working directory does not belong to a Jujutsu repository. File: " .. object.filename)
  assert(vim.startswith(object.filename, ctx.root), "Unable to determine Jujutsu root directory for. File: " .. object.filename)
  local path = vim.fn.trim(vim.fn.strpart(object.filename, #ctx.root), "/", 1)
  local dummy_change = api.construct_dummy_change(object.change_id or "@")
  local winid = vim.api.nvim_get_current_win()
  local pos = vim.api.nvim_win_get_cursor(winid)
  api.object_edit(ctx, path, dummy_change, {
    callback = function()
      api.set_cursor(winid, pos)
    end,
  })
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jread(args)
  local object = {}
  if #args.fargs > 0 then
    object = parsers.parse_object(args.fargs[1]) or {}
  end
  local buf_name = vim.fn.expand("%")
  local target_name = object.filename and object.filename ~= "" and object.filename or buf_name
  assert(target_name ~= "", "No file specified")
  local root
  local path
  local cur_file = buf_name ~= "" and not vim.startswith(buf_name, "jiejie://") and vim.fn.fnamemodify(buf_name, ":p") or buf_name
  if vim.startswith(target_name, "jiejie://") then
    local url, url_err = parsers.parse_url(target_name)
    if not url then
      vim.notify(url_err or ("Unknown URL: " .. target_name), vim.log.levels.ERROR)
      return
    end
    assert(url.path, "Path not specified in URL: " .. target_name)
    root = url.root
    path = url.path
  else
    local abs_target = vim.fn.fnamemodify(target_name, ":p")
    local directory = vim.fn.fnamemodify(abs_target, ":h")
    root = jujutsu.get_root(directory)
    if not root and cur_file ~= "" then
      if vim.startswith(cur_file, "jiejie://") then
        local url = parsers.parse_url(cur_file)
        root = url and url.root or nil
      else
        root = jujutsu.get_root(vim.fn.fnamemodify(cur_file, ":h"))
      end
    end
    assert(root, "Working directory does not belong to a Jujutsu repository. File: " .. target_name)
    local is_explicit_relative = object.filename
      and object.filename ~= ""
      and not vim.startswith(object.filename, "/")
      and not vim.startswith(object.filename, "./")
      and not vim.startswith(object.filename, "../")
      and abs_target ~= cur_file
    if is_explicit_relative then
      path = object.filename
    elseif vim.startswith(abs_target, root) then
      path = vim.fn.trim(vim.fn.strpart(abs_target, #root), "/", 1)
    elseif object.filename and object.filename ~= "" then
      path = object.filename
    else
      error("Unable to determine Jujutsu root directory for. File: " .. target_name)
    end
  end
  local ctx = context.get_context(root)
  assert(ctx, "Working directory does not belong to a Jujutsu repository. File: " .. target_name)
  local change_id = #args.fargs == 0 and "@-" or (object.change_id or "@-")
  local dummy_change = api.construct_dummy_change(change_id)
  local winid = vim.api.nvim_get_current_win()
  local pos = vim.api.nvim_win_get_cursor(winid)
  local start_line, end_line = 0, -1
  if args.range == 1 then
    start_line = args.line1
    end_line = args.line1
  elseif args.range == 2 then
    start_line = args.line1 - 1
    end_line = args.line2
  end
  api.object_read(ctx, path, dummy_change, {
    start_line = start_line,
    end_line = end_line,
    callback = function()
      if args.range == 0 then
        api.set_cursor(winid, pos)
      end
    end,
  })
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jdiffsplit(args)
  local spilt_direction = args.name == "Jvdiffsplit" and api.SPLIT_DIRECTION.vertical or args.name == "Jhdiffsplit" and api.SPLIT_DIRECTION.horizontal or nil
  local files = {}
  local src = getFile(vim.fn.expand("%"))
  table.insert(files, { path = src.path, change = api.construct_dummy_change(src.change_id or "@") })
  local ctx = context.get_context(src.root)
  assert(ctx, "Working directory does not belong to a Jujutsu repository. File: " .. src.filename)
  if #args.fargs > 0 then
    local dst_object = parsers.parse_object(args.fargs[1]) or {}
    if vim.startswith(dst_object.change_id, "@") then
      local ancestors = api.get_adjacent_changes(ctx, api.construct_dummy_change(dst_object.change_id))
      for _, change in ipairs(ancestors) do
        table.insert(files, { path = dst_object.filename or src.path, change = change })
      end
    else
      table.insert(files, { path = dst_object.filename or src.path, change = api.construct_dummy_change(dst_object.change_id) })
    end
  end
  api.diff_split(ctx, files, { split_direction = spilt_direction })
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jlog(args)
  local file = nil
  local src_change = api.construct_dummy_change("@")
  if args.range == 1 and args.count == 0 then
    file = getFile(vim.fn.expand("%"))
  elseif #args.fargs == 1 then
    file = getFile(args.fargs[1])
  end
  if file and file.change_id then
    src_change = api.construct_dummy_change(file.change_id)
  end
  local ctx = context.get_context(file and file.root)
  assert(ctx, "Working directory does not belong to a Jujutsu repository. Directory: " .. vim.fn.getcwd())
  api.load_history(ctx, src_change, {
    file = file,
    jump = not args.bang,
    location_list = args.name == "JlLog",
    on_notify = vim.notify,
  })
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jblame(args)
  local file = getFile(vim.fn.expand("%"))
  local ctx = context.get_context(file.root)
  assert(ctx, "Working directory does not belong to a Jujutsu repository. File: " .. file.filename)
  local revision = #args.fargs > 0 and args.fargs[1] or file.change_id
  annotate.open(ctx, file.path, { revision = revision })
end

--- Resolve context from the current buffer or working directory
--- @return Context
local function get_current_context()
  local bufname = vim.api.nvim_buf_get_name(0)
  local root
  if vim.startswith(bufname, "jiejie://") then
    local url = parsers.parse_url(bufname)
    root = url and url.root or nil
  elseif bufname ~= "" then
    local directory = vim.fn.fnamemodify(bufname, ":p:h")
    root = jujutsu.get_root(directory)
  end
  local ctx = context.get_context(root)
  assert(ctx, "Working directory does not belong to a Jujutsu repository")
  return ctx
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jbrowse(args)
  local ctx = get_current_context()
  browse.open(ctx, {
    object = #args.fargs > 0 and args.fargs[1] or nil,
    line1 = args.range > 0 and args.line1 or nil,
    line2 = args.range == 2 and args.line2 or nil,
    copy = args.bang,
  })
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jpr(args)
  local ctx = get_current_context()
  commands.pr(ctx, "pr", args.fargs, { force = args.bang })
end

--- Resolve target change(s) for :Jsign / :Junsign from fargs, cursor in log buffer, or "@"
--- @param fargs string[]
--- @return Change[]
local function resolve_sign_changes(fargs)
  if fargs and #fargs > 0 then
    return vim.tbl_map(function(rev)
      return api.construct_dummy_change(rev)
    end, fargs)
  end
  if vim.bo.filetype == "jiejie" then
    local buf = vim.api.nvim_get_current_buf()
    local lnum = vim.api.nvim_win_get_cursor(0)[1]
    while lnum > 0 do
      local ch = parsers.parse_change(vim.fn.getbufoneline(buf, lnum), lnum)
      if ch then
        return { ch }
      end
      lnum = lnum - 1
    end
  end
  return { api.construct_dummy_change("@") }
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jsign(args)
  local ctx = get_current_context()
  local changes = resolve_sign_changes(args.fargs)
  api.change_sign(ctx, changes, { force = args.bang, on_notify = vim.notify })
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Junsign(args)
  local ctx = get_current_context()
  local changes = resolve_sign_changes(args.fargs)
  api.change_unsign(ctx, changes, { force = args.bang, on_notify = vim.notify })
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jconflicts(args)
  local ctx = get_current_context()
  local revision = #args.fargs > 0 and args.fargs[1] or nil
  conflicts.list_conflicts(ctx, {
    revision = revision,
    jump = not args.bang,
    location_list = args.name == "Jlconflicts",
  })
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jresolve(args)
  local file_arg = #args.fargs > 0 and args.fargs[1] or vim.fn.expand("%")
  local file = getFile(file_arg)
  local ctx = context.get_context(file.root)
  assert(ctx, "Working directory does not belong to a Jujutsu repository. File: " .. file.filename)
  local change = api.construct_dummy_change(file.change_id or "@")
  conflicts.resolve(ctx, file.path, {
    change = change,
    external = args.bang,
  })
end

--- @param args vim.api.keyset.create_user_command.command_args Command arguments
function M.Jupdate(args)
  local file = nil
  if args.range == 1 and args.count == 0 then
    file = getFile(vim.fn.expand("%"))
  elseif #args.fargs == 1 then
    file = getFile(args.fargs[1])
  end
  local ctx = file and context.get_context(file.root) or get_current_context()
  assert(ctx, "Working directory does not belong to a Jujutsu repository. Directory: " .. vim.fn.getcwd())
  api.cli(ctx, "workspace", {
    args = { "update-stale" },
    on_notify = vim.notify,
    on_exit = function()
      require("jiejie.log_dirty_check").reload_affected(ctx.root)
    end,
  })
end

--- Configure commands
function M.setup()
  local cmdOpts = { desc = "Jujutsu command wrapper - shows log when no argument is provided", nargs = "*", range = 2, bang = true, complete = "file" }
  if vim.fn.exists(":J") ~= 2 then
    vim.api.nvim_create_user_command("J", M.Jj, cmdOpts)
  end
  vim.api.nvim_create_user_command("Jj", M.Jj, cmdOpts)
  vim.api.nvim_create_user_command("JJ", M.Jj, cmdOpts)
  vim.api.nvim_create_user_command("Jedit", M.Jedit, { desc = ":edit a jiejie-object", nargs = "?" })
  vim.api.nvim_create_user_command("Jread", M.Jread, { desc = ":read a jiejie-object into the current buffer", nargs = "?", range = true })
  vim.api.nvim_create_user_command("Jdiffsplit", M.Jdiffsplit, { desc = "Perform a vimdiff against the given file", nargs = "?", bang = true })
  vim.api.nvim_create_user_command(
    "Jvdiffsplit",
    M.Jdiffsplit,
    { desc = "Perform a vimdiff against the given file, but always split vertically", nargs = "?", bang = true }
  )
  vim.api.nvim_create_user_command(
    "Jhdiffsplit",
    M.Jdiffsplit,
    { desc = "Perform a vimdiff against the given file, but always split horizontally", nargs = "?", bang = true }
  )
  vim.api.nvim_create_user_command(
    "JcLog",
    M.Jlog,
    { desc = "Load the change history into the quickfix list.", nargs = "?", bang = true, count = 0, complete = "file" }
  )
  vim.api.nvim_create_user_command(
    "JlLog",
    M.Jlog,
    { desc = "Load the change history into the location list.", nargs = "?", bang = true, count = 0, complete = "file" }
  )
  vim.api.nvim_create_user_command("Jblame", M.Jblame, { desc = "Show file annotations (jj file annotate) in a scrollbound split", nargs = "?" })
  vim.api.nvim_create_user_command("Jbrowse", M.Jbrowse, { desc = "Open current file or revision in browser (! to copy URL)", nargs = "?", range = true, bang = true })
  vim.api.nvim_create_user_command("Jpr", M.Jpr, { desc = "Open a new PR in browser or checkout a PR by ID", nargs = "*", bang = true })
  vim.api.nvim_create_user_command("Jsign", M.Jsign, { desc = "Cryptographically sign revision(s) (defaults to @ or change under cursor)", nargs = "*", bang = true })
  vim.api.nvim_create_user_command("Junsign", M.Junsign, { desc = "Drop cryptographic signature from revision(s) (defaults to @ or change under cursor)", nargs = "*", bang = true })
  vim.api.nvim_create_user_command(
    "Jconflicts",
    M.Jconflicts,
    { desc = "List conflicted files into the quickfix list (! to not jump)", nargs = "?", bang = true }
  )
  vim.api.nvim_create_user_command(
    "Jlconflicts",
    M.Jconflicts,
    { desc = "List conflicted files into the location list (! to not jump)", nargs = "?", bang = true }
  )
  vim.api.nvim_create_user_command(
    "Jresolve",
    M.Jresolve,
    { desc = "Open 3-way merge view for a conflicted file (! to run jj resolve in terminal)", nargs = "?", bang = true, complete = "file" }
  )
  vim.api.nvim_create_user_command("Jupdate", M.Jupdate, { desc = "Update a stale workspace", count = 0 })
  local id = vim.api.nvim_create_augroup("Jiejie", {})
  require("jiejie.log").setup(id)
  require("jiejie.log_dirty_check").setup()
end

return M
