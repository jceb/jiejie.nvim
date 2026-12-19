local buffer = require("jiejie.buffer")
local log_buffer = require("jiejie.log_buffer")
local evolog = require("jiejie.evolog")
local oplog = require("jiejie.oplog")
local context = require("jiejie.context")
local jujutsu = require("jiejie.jujutsu")
local log_view = require("jiejie.log_view")
local parsers = require("jiejie.parsers")
local config = require("jiejie.config")

--- Jujutsu log related operations
local M = {}

--- Template to retrieve log entries
M.template =
  [[change_id.shortest() ++ if(divergent, "??") ++ "\t" ++ "†" ++ if(empty, "(empty) ") ++ "‡" ++ if(description.first_line().len() == 0, "(no description set)", description.first_line()) ++ "⌠" ++ if(bookmarks.len() > 0, " " ++ bookmarks) ++ "⌡" ++ if(tags.len() > 0, " " ++ tags) ++ "∫" ++ "" ++ "∬" ++ if(conflict, " conflict") ++ "∭" ++ if(working_copies.len() > 0, " " ++ working_copies) ++ "∮" ++ if(immutable, " immutable") ++ "∴" ++ change_id ++ "∵ " ++ format_short_signature(author) ++ "≁" ++ author.email() ++ "∶" ++ if(divergent, " divergent") ++ "∷" ++ commit_id ++ "∼" ++ if(current_working_copy, " current working copy") ++ "∾" ++ parents.len() ++ "∿" ++ if(signature, " " ++ if(signature.status() == "good", "🔒", if(signature.status() == "unknown", "⚠️", "🚫"))) ++ "\n"]]

--- Load/reload log contents into the jujutsu buffer
--- @param ctx Context context
--- @param callback fun(ctx: Context) Asynchronous callback
M.load = function(ctx, callback)
  local log_diff = require("jiejie.log_diff")
  local api = require("jiejie.api")
  local prev_open = log_diff.get_expanded_map(ctx.buf)
  local cmd = "log"
  local current_log_view = log_view.get_log_view_current(ctx.buf)
  assert(current_log_view, "Current log view is undefined")
  local idx = 1
  local build_log_view = function(views)
    local sepaator = "·"
    return table.concat(
      vim.iter(views):fold({}, function(acc, v)
        local view = idx .. sepaator .. (v.description or v.revset)
        if v.id == current_log_view.id and v.revset == current_log_view.revset then
          table.insert(acc, "†" .. view .. "‡")
        else
          table.insert(acc, view)
        end
        idx = idx + 1
        return acc
      end),
      " "
    )
  end
  local header_log_view = build_log_view(log_view.LOG_VIEWS)
  local header_log_view_dynamic = build_log_view(log_view.LOG_VIEWS_DYNAMIC)
  local excluded_revset = config.get().excluded_revset
  local args = {
    "-n",
    tostring(ctx.log_revisions or config.get().log_revisions),
    "-s",
    "-T",
    M.template,
    "-r",
    "(" .. current_log_view.revset .. " | @)" .. (excluded_revset ~= "" and (" ~ (" .. excluded_revset .. ")") or ""),
  }
  args = vim.list_extend(args, current_log_view.paths or {})
  local function cli_async(subcmd, subargs)
    return vim.async.run(function()
      return vim.async.await(function(cb)
        local done = false
        local function finish(val)
          if not done then
            done = true
            cb(val)
          end
        end
        local handle = jujutsu.cli(ctx, subcmd, {
          args = subargs,
          error_on_failure = false,
          notify_on_failure = false,
          on_exit = vim.schedule_wrap(function(out)
            finish(out)
          end),
        })
        if type(handle) == "table" and handle.code ~= nil then
          finish(handle)
        elseif not handle then
          finish(nil)
        end
      end)
    end)
  end
  return vim.async.run(function()
    local log_task = cli_async(cmd, args)
    local op_task = cli_async("operation", { "log", "-n", "1", "--no-graph", "-T", 'id.short(4) ++ " " ++ user ++ " " ++ description' })
    local out = vim.async.await(log_task)

    local rendered_data
    local new_expansions = {}
    if out and out.code == 0 then
      local raw_data = vim.split(out.stdout, "\n")
      if next(prev_open) ~= nil then
        local pending = {}
        local current_change = nil
        for i, line in ipairs(raw_data) do
          local ch = parsers.parse_change(line, i)
          if ch then
            current_change = ch
          elseif current_change then
            local f = parsers.parse_filename(line, i)
            if f then
              local cid = api.get_change_id(current_change)
              local cached = prev_open[cid] and prev_open[cid][f.filename]
              if cached then
                if cached.commit_id and current_change.commit_id and cached.commit_id == current_change.commit_id and cached.lines then
                  pending[i] = {
                    change_id = cid,
                    commit_id = current_change.commit_id,
                    filename = f.filename,
                    lines = cached.lines,
                  }
                else
                  pending[i] = {
                    change_id = cid,
                    commit_id = current_change.commit_id,
                    filename = f.filename,
                    task = cli_async("diff", { "--git", "-r", cid, f.filename }),
                  }
                end
              end
            end
          end
        end

        for _, item in pairs(pending) do
          if item.task then
            local diff_res = vim.async.await(item.task)
            if diff_res and diff_res.code == 0 then
              item.lines = log_diff.extract_diff_lines(diff_res.stdout)
            end
          end
        end

        rendered_data = {}
        for i, line in ipairs(raw_data) do
          table.insert(rendered_data, line)
          local item = pending[i]
          if item and item.lines and #item.lines > 0 then
            for _, dline in ipairs(item.lines) do
              table.insert(rendered_data, dline)
            end
            table.insert(new_expansions, {
              change_id = item.change_id,
              commit_id = item.commit_id,
              filename = item.filename,
              length = #item.lines,
              lines = item.lines,
            })
          end
        end
      else
        rendered_data = raw_data
      end
    end

    local res = vim.async.await(op_task)
    vim.schedule(function()
      if not out then
        if callback then
          callback(nil)
        end
        return
      end
      if out.code ~= 0 then
        vim.notify("Error getting log:\n" .. (out.stderr or ""), vim.log.levels.ERROR)
        if callback then
          callback(nil)
        end
        return
      end
      local dynamic_view_key = "[count]ss "
      local headers = {
        buffer.create_header("Help", "g?"),
        buffer.create_header("Reload", "R"),
        buffer.create_header("View", dynamic_view_key .. header_log_view),
      }
      if header_log_view_dynamic ~= "" then
        table.insert(headers, buffer.create_header("Dynamic View", dynamic_view_key .. header_log_view_dynamic))
      end
      if res and res.code == 0 then
        headers = vim.list_extend(headers, { buffer.create_header("Last operation", "so " .. vim.trim(res.stdout)) })
      end
      ctx.curpos = buffer.render(ctx, rendered_data, headers)
      log_diff.set_expanded_list(ctx.buf, new_expansions)
      if callback then
        callback(ctx)
      end
    end)
  end)
end

--- Load/reload object contents
--- @param ctx Context context
--- @param url JiejieURL File url
--- @param callback fun(ctx: Context) Asynchronous callback
M.load_object = function(ctx, url, callback)
  local cmd, args, filetype
  if not url.path then
    cmd = url.is_oprev and "operation" or "show"
    args = url.is_oprev and {
      "show",
      url.revision,
      "-p",
      "-s",
    } or {
      "-r",
      url.revision,
      "-s",
      "--git",
    }
    filetype = url.is_oprev and "jiejie_opchange" or "jiejie_change"
  else
    cmd = "file"
    args = {
      "show",
      "-r",
      url.revision,
      url.path,
    }
  end
  return jujutsu.cli(ctx, cmd, {
    args = args,
    on_exit = vim.schedule_wrap(function(res)
      local data
      if res.code ~= 0 then
        -- error("Error getting object contents:\n" .. res.stderr)
        data = {}
      else
        data = vim.split(res.stdout, "\n")
      end
      buffer.render_file(ctx, data, { filetype = filetype })
      if callback then
        callback(ctx)
      end
    end),
  })
end

--- Setup log model
--- @param id number Auto-command group ID
function M.setup(id)
  vim.api.nvim_create_autocmd("ShellCmdPost", {
    pattern = "*",
    group = id,
    callback = function()
      vim.cmd.checktime()
      local ctx = context.get_context(vim.b.jiejie_root)
      local log_dirty_check = require("jiejie.log_dirty_check")
      log_dirty_check.dirty_mark_all_content(ctx and ctx.root or nil)
      log_dirty_check.do_dirty_check()
    end,
  })
  vim.api.nvim_create_autocmd("BufWritePost", {
    pattern = "*",
    group = id,
    callback = function(ev)
      if vim.b[ev.buf].jiejie_check == false then
        return
      end
      local file_stats = vim.uv.fs_stat(ev.file)
      if file_stats then
        vim.cmd.checktime()
        if not vim.b[ev.buf].jiejie_check then
          vim.b[ev.buf].jiejie_check = true
          vim.b[ev.buf].jiejie_root = jujutsu.get_root(vim.fn.fnamemodify(ev.file, ":h"))
          if not vim.b[ev.buf].jiejie_root then
            vim.b[ev.buf].jiejie_check = false
          end
        end
        local ctx = context.get_context(vim.b[ev.buf].jiejie_root)
        if ctx then
          local log_dirty_check = require("jiejie.log_dirty_check")
          log_dirty_check.dirty_mark_all_content(ctx.root)
        end
      else
        vim.b[ev.buf].jiejie_check = false
      end
    end,
  })
  --- Load a jiejie:// buffer (used by BufReadCmd, SessionLoadPost, and BufWinEnter)
  --- @param buf number Buffer ID
  --- @param file string Buffer name (jiejie:// URL)
  --- @param opts? {from_bufread?: boolean, on_done?: fun()}
  local function load_jiejie_buffer(buf, file, opts)
    local lopts = opts or {}
    if not vim.api.nvim_buf_is_valid(buf) then
      if lopts.on_done then
        lopts.on_done()
      end
      return
    end
    local target_file = (file and file ~= "") and file or vim.api.nvim_buf_get_name(buf)
    if lopts.from_bufread then
      vim.cmd.doau("BufReadPre")
    end
    local url, url_err = parsers.parse_url(target_file)
    if not url then
      if lopts.on_done then
        lopts.on_done()
      end
      vim.notify(url_err or ("Error: unknown URL: " .. target_file), vim.log.levels.ERROR)
      return
    end
    vim.b[buf].jiejie_loading = true
    local function finish(fire_bufreadpost)
      if vim.api.nvim_buf_is_valid(buf) then
        vim.b[buf].jiejie_loading = false
        vim.b[buf].jiejie_loaded = true
        if fire_bufreadpost and lopts.from_bufread then
          vim.api.nvim_buf_call(buf, function()
            vim.cmd.doau("BufReadPost")
          end)
        end
      end
      if lopts.on_done then
        lopts.on_done()
      end
    end
    local function handle_started(handle)
      if not handle then
        if vim.api.nvim_buf_is_valid(buf) then
          vim.b[buf].jiejie_loading = false
        end
        if lopts.on_done then
          lopts.on_done()
        end
      end
    end
    if url.is_log or url.is_evolog or url.is_oplog then
      local ctx = context.get_context(url.root)
      if not ctx then
        handle_started(nil)
        return
      end
      ctx.buf = buf
      if vim.api.nvim_get_current_buf() == buf then
        local bdir = vim.fs.joinpath(url.root, url.path and vim.fs.dirname(url.path) or "")
        if vim.fn.isdirectory(bdir) then
          vim.cmd({ cmd = "bcd", args = { bdir } })
        end
      end
      if url.is_log then
        ctx.bufs = vim.tbl_extend("force", ctx.bufs or {}, { log = ctx.buf })
        handle_started(M.load(ctx, function(_ctx)
          context.set_context(_ctx)
          log_buffer.setup_buffer(_ctx, buffer.BUFFER_TYPE.LOG)
          vim.cmd.doau("User JiejieLogLoaded")
          finish(true)
        end))
      elseif url.is_evolog then
        ctx.bufs = vim.tbl_extend("force", ctx.bufs or {}, { evolog = ctx.buf })
        handle_started(evolog.load(ctx, url.revision, function(_ctx)
          context.set_context(_ctx)
          log_buffer.setup_buffer(_ctx, buffer.BUFFER_TYPE.EVOLOG)
          vim.cmd.doau("User JiejieEvoLogLoaded")
          finish(true)
        end))
      elseif url.is_oplog then
        ctx.bufs = vim.tbl_extend("force", ctx.bufs or {}, { oplog = ctx.buf })
        handle_started(oplog.load(ctx, function(_ctx)
          context.set_context(_ctx)
          log_buffer.setup_buffer(_ctx, buffer.BUFFER_TYPE.OPLOG)
          vim.cmd.doau("User JiejieOpLogLoaded")
          finish(true)
        end))
      end
    else
      -- Regular file / commit buffers
      handle_started(M.load_object({ root = url.root, buf = buf, curpos = nil }, url, function()
        local winid = nil
        local current_winid = vim.api.nvim_get_current_win()
        local bufid = vim.api.nvim_win_get_buf(current_winid)
        -- For some reason, the current window does not contain the exepected jiejie buffer. Hunt for it.
        if bufid ~= buf then
          local wins = vim.api.nvim_list_wins()
          for _, _winid in ipairs(wins) do
            if vim.api.nvim_win_get_buf(_winid) == buf then
              winid = _winid
              break
            end
          end
        end
        if not winid then
          winid = current_winid
        end
        local winnr = vim.api.nvim_win_get_number(winid)
        -- dectect file type
        vim.cmd.windo({ range = { winnr }, args = { "filetype", "detect" } })
        vim.cmd.windo({ range = { winnr }, args = { "doau", "BufReadPost" } })
        require("jiejie.object_mappings").setup_buffer(buf, url)
        local bdir = vim.fs.joinpath(url.root, url.path and vim.fs.dirname(url.path) or "")
        if vim.fn.isdirectory(bdir) then
          vim.cmd.windo({ range = { winnr }, args = { "bcd", vim.fn.fnameescape(bdir) } })
          vim.wo[winid].winbar = "[rv] " .. (url.revision or "<unknown>")
        end

        if bufid ~= buf then
          -- special handling for when the file is loaded in a window that is not the current one
          vim.api.nvim_tabpage_set_win(0, current_winid)
        end
        finish()
      end))
    end
  end

  local function restore_visible_buffers()
    local queues = {}
    local seen = {}
    for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local buf = vim.api.nvim_win_get_buf(winid)
      if not seen[buf] then
        seen[buf] = true
        local name = vim.api.nvim_buf_get_name(buf)
        if vim.startswith(name, "jiejie://") and not vim.b[buf].jiejie_loaded and not vim.b[buf].jiejie_loading then
          local ok, url = pcall(parsers.parse_url, name)
          if ok and url and url.root and (url.is_log or url.is_evolog or url.is_oplog) then
            queues[url.root] = queues[url.root] or {}
            table.insert(queues[url.root], { buf = buf, file = name })
          end
        end
      end
    end
    for _, queue in pairs(queues) do
      local function next_item(idx)
        local item = queue[idx]
        if not item then
          return
        end
        load_jiejie_buffer(item.buf, item.file, {
          on_done = function()
            next_item(idx + 1)
          end,
        })
      end
      next_item(1)
    end
  end

  vim.api.nvim_create_autocmd("BufReadCmd", {
    pattern = "jiejie://*",
    group = id,
    callback = function(ev)
      load_jiejie_buffer(ev.buf, ev.file, { from_bufread = true })
    end,
  })
  vim.api.nvim_create_autocmd("SessionLoadPost", {
    pattern = "*",
    group = id,
    callback = function()
      vim.schedule(restore_visible_buffers)
    end,
  })
  vim.api.nvim_create_autocmd("BufWinEnter", {
    pattern = "jiejie://*",
    group = id,
    callback = function(ev)
      if vim.b[ev.buf].jiejie_loaded or vim.b[ev.buf].jiejie_loading then
        return
      end
      load_jiejie_buffer(ev.buf, ev.file)
    end,
  })
end

return M
