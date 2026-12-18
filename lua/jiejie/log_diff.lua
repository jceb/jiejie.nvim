local jujutsu = require("jiejie.jujutsu")
local parsers = require("jiejie.parsers")

--- @class DiffWindow
--- @field winid number Window number

--- Set file as unexpanded
--- @param buf number Buffer ID
--- @param change_id string ChangeID
--- @param filename string File name
local function unset_expanded(buf, change_id, filename)
  local target_buf = buf or 0
  vim.b[target_buf].jiejie_diff_expansion = vim.tbl_filter(function(e)
    if e and e.change_id == change_id and e.filename == filename then
      return false
    end
    return true
  end, vim.b[target_buf].jiejie_diff_expansion or {})
end

--- Set file as expanded
--- @param buf number Buffer ID
--- @param diff_expansion DiffExpansion
local function set_expanded(buf, diff_expansion)
  local target_buf = buf or 0
  unset_expanded(target_buf, diff_expansion.change_id, diff_expansion.filename)
  local diffs = vim.list_extend(vim.b[target_buf].jiejie_diff_expansion or {}, { diff_expansion })
  vim.b[target_buf].jiejie_diff_expansion = diffs
end

--- Get DiffExpansion status
--- @param buf number Buffer ID
--- @param change_id string ChangeID
--- @param filename string File name
--- @return table?
local function get_expanded(buf, change_id, filename)
  local target_buf = buf or 0
  local res = vim.tbl_filter(function(e)
    if e and e.change_id == change_id and e.filename == filename then
      return true
    end
    return false
  end, vim.b[target_buf].jiejie_diff_expansion or {})
  if #res > 0 then
    return res[1]
  end
end

--- Opeations that help with diff integration into the log view
local M = {}

local DIFF_MAP_INDICES = { 1, 2, 3, 4 }

--- Execute `:diffget` or `:diffput` against the `index`-th diff-mode window in the current tabpage.
--- @param action "diffget" | "diffput"
--- @param index integer 1-based index among diff-mode windows in the current tabpage
--- @param range? [integer, integer] Optional 1-based line range
--- @return boolean
function M.diff_transfer(action, index, range)
  if not vim.wo.diff then
    vim.notify("Current window is not in diff mode", vim.log.levels.WARN)
    return false
  end
  local diff_wins = {}
  for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.wo[winid].diff then
      table.insert(diff_wins, winid)
    end
  end
  local target_win = diff_wins[index]
  if not target_win or not vim.api.nvim_win_is_valid(target_win) then
    vim.notify("Diff window " .. index .. " not found", vim.log.levels.WARN)
    return false
  end
  local target_buf = vim.api.nvim_win_get_buf(target_win)
  vim.cmd({ cmd = action, args = { tostring(target_buf) }, range = range })
  return true
end

--- Register convenience diffget/diffput mappings (`d1o`..`d4o`, `d1p`..`d4p`) and `dq` on a buffer
--- @param buf number Buffer ID
--- @param ctx? Context Optional context for `dq`
function M.setup_diff_mappings(buf, ctx)
  if not buf or not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  for _, idx in ipairs(DIFF_MAP_INDICES) do
    for _, spec in ipairs({
      { suffix = "o", action = "diffget", desc = "Diffget from diff window " .. idx },
      { suffix = "p", action = "diffput", desc = "Diffput to diff window " .. idx },
    }) do
      local lhs = "d" .. idx .. spec.suffix
      vim.keymap.set("n", lhs, function()
        M.diff_transfer(spec.action, idx)
      end, { buffer = buf, nowait = true, desc = spec.desc })
      vim.keymap.set("x", lhs, function()
        local l1 = vim.fn.line("v")
        local l2 = vim.fn.line(".")
        if l1 > l2 then
          l1, l2 = l2, l1
        end
        local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
        vim.api.nvim_feedkeys(esc, "nx", false)
        M.diff_transfer(spec.action, idx, { l1, l2 })
      end, { buffer = buf, nowait = true, desc = spec.desc })
    end
  end
  vim.keymap.set("n", "dq", function()
    M.diff_close(ctx or {})
  end, { buffer = buf, nowait = true, desc = "Close diff" })
end

--- Remove convenience diffget/diffput mappings and `dq` from a buffer
--- @param buf number Buffer ID
function M.cleanup_diff_mappings(buf)
  if not buf or not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  for _, idx in ipairs(DIFF_MAP_INDICES) do
    for _, suffix in ipairs({ "o", "p" }) do
      pcall(vim.keymap.del, { "n", "x" }, "d" .. idx .. suffix, { buffer = buf })
    end
  end
  pcall(vim.keymap.del, "n", "dq", { buffer = buf })
end

--- Closes open windows and buffers associated with a diff
--- @param ctx? Context context
--- @param opts? {tabid?: number} Options
--- - tabid: Closes windows on this tab, if not provided, the current tab is used
function M.diff_close(ctx, opts)
  local lopts = opts or {}
  local buffer_helpers = require("jiejie.log_buffer_helpers")
  local cur_win = vim.api.nvim_get_current_win()
  if not ctx or not buffer_helpers.is_valid(ctx.buf) then
    local diff_wins = {}
    local cur_is_diff = false
    for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.wo[winid].diff then
        table.insert(diff_wins, winid)
        if winid == cur_win then
          cur_is_diff = true
        end
      end
    end
    local keep_win = cur_is_diff and cur_win or diff_wins[1]
    for _, winid in ipairs(diff_wins) do
      M.cleanup_diff_mappings(vim.api.nvim_win_get_buf(winid))
      if winid ~= keep_win then
        vim.api.nvim_win_close(winid, false)
      end
    end
    if keep_win and vim.api.nvim_win_is_valid(keep_win) then
      local winnr = vim.api.nvim_win_get_number(keep_win)
      vim.cmd.windo({ range = { winnr }, args = { "diffoff" } })
    end
    return ctx
  end
  local tabid = "id_" .. tostring(lopts.tabid or vim.api.nvim_get_current_tabpage())
  --- @type table<string, DiffWindow[]>
  local windows = vim.b[ctx.buf].jiejie_diff_windows or {}
  local tab_wins = windows[tabid] or {}
  local keep_win = nil
  for _, win in ipairs(tab_wins) do
    if win.winid == cur_win then
      keep_win = cur_win
      break
    end
  end
  keep_win = keep_win or (tab_wins[1] and tab_wins[1].winid)
  for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    for _, win in ipairs(tab_wins) do
      if win.winid == winid then
        M.cleanup_diff_mappings(vim.api.nvim_win_get_buf(winid))
        if winid ~= keep_win then
          vim.api.nvim_win_close(win.winid, false)
        else
          local winnr = vim.api.nvim_win_get_number(winid)
          vim.cmd.windo({ range = { winnr }, args = { "diffoff" } })
        end
      end
    end
  end
  windows[tabid] = nil
  vim.b[ctx.buf].jiejie_diff_windows = windows
  return ctx
end

--- Mark a window and buffer as associated with a diff
--- @param ctx Context context
--- @param opts? {winid?: number} Options
--- - winid: If not provided, the current window is used
--- @return Context?
function M.diff_mark(ctx, opts)
  assert(ctx, "Context not provided: ctx")
  local lopts = opts or {}
  local buffer_helpers = require("jiejie.log_buffer_helpers")
  if not buffer_helpers.is_valid(ctx.buf) then
    return
  end
  local winid = lopts.winid or vim.api.nvim_get_current_win()
  local tabid = "id_" .. tostring(vim.api.nvim_get_current_tabpage())
  --- @type table<string, DiffWindow[]>
  local windows = (vim.b[ctx.buf].jiejie_diff_windows or {})
  local tabwindows = windows[tabid] or {}
  if #(vim.tbl_filter(function(win)
    return win.winid == winid
  end, tabwindows)) > 0 then
    -- Window is already registered
    return
  end
  table.insert(tabwindows, { winid = winid })
  windows[tabid] = tabwindows
  vim.b[ctx.buf].jiejie_diff_windows = windows
  return ctx
end

--- Test if diff is shown for this filename
--- @param file ModifiedFile File name
--- @param change Change Change data
--- @param ctx? Context context
--- @return boolean
function M.diff_shown(file, change, ctx)
  local api = require("jiejie.api")
  local res = get_expanded(ctx and ctx.buf or 0, api.get_change_id(change), file.filename)
  return res and true or false
end

--- Extract hunk/binary diff lines from `jj diff --git` stdout
--- @param stdout? string
--- @return string[]?
function M.extract_diff_lines(stdout)
  local diff = vim.split(vim.trim(stdout or ""), "\n")
  local offset = 0
  for index, line in ipairs(diff) do
    if vim.startswith(line, "Binary ") or parsers.parse_hunk(line, 23, 0) then
      offset = index
      break
    end
  end
  if offset == 0 or not diff[offset] then
    return nil
  end
  return { unpack(diff, offset) }
end

--- Snapshot currently expanded diffs for a buffer keyed by `change_id -> filename -> DiffExpansion`
--- @param buf? number Buffer ID
--- @return table<string, table<string, DiffExpansion>>
function M.get_expanded_map(buf)
  local target_buf = buf or 0
  if target_buf ~= 0 and not vim.api.nvim_buf_is_valid(target_buf) then
    return {}
  end
  local map = {}
  for _, entry in ipairs(vim.b[target_buf].jiejie_diff_expansion or {}) do
    if entry and entry.change_id and entry.filename then
      map[entry.change_id] = map[entry.change_id] or {}
      map[entry.change_id][entry.filename] = entry
    end
  end
  return map
end

--- Replace the expanded diff list for a buffer
--- @param buf? number Buffer ID
--- @param list DiffExpansion[]
function M.set_expanded_list(buf, list)
  local target_buf = buf or 0
  if target_buf ~= 0 and not vim.api.nvim_buf_is_valid(target_buf) then
    return
  end
  vim.b[target_buf].jiejie_diff_expansion = list or {}
end

--- Show diff for multiple `{ file, change }` entries concurrently and insert in reverse line order
--- @param ctx Context context
--- @param items { file: ModifiedFile, change: Change }[] Entries to show
--- @param opts? { on_done?: fun(), on_notify?: fun(msg: string, level: integer) }
function M.diff_show_many(ctx, items, opts)
  local api = require("jiejie.api")
  local lopts = opts or {}
  local buf = ctx.buf or 0
  local to_show = {}
  for _, item in ipairs(items) do
    if not get_expanded(buf, api.get_change_id(item.change), item.file.filename) then
      table.insert(to_show, item)
    end
  end
  if #to_show == 0 then
    if lopts.on_done then
      lopts.on_done()
    end
    return
  end

  local start_tick = vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_get_changedtick(buf) or nil
  vim.async.run(function()
    local tasks = {}
    for i, item in ipairs(to_show) do
      tasks[i] = vim.async.run(function()
        return vim.async.await(function(cb)
          local done = false
          local function finish(val)
            if not done then
              done = true
              cb(val)
            end
          end
          local handle = jujutsu.cli(ctx, "diff", {
            args = { "--git", "-r", api.get_change_id(item.change), item.file.filename },
            notify_on_failure = false,
            error_on_failure = false,
            on_exit = function(out)
              finish(out)
            end,
          })
          if type(handle) == "table" and handle.code ~= nil then
            finish(handle)
          elseif not handle then
            finish(nil)
          end
        end)
      end)
    end

    local results = {}
    for i, task in ipairs(tasks) do
      results[i] = vim.async.await(task)
    end

    vim.schedule(function()
      if not vim.api.nvim_buf_is_valid(buf) then
        return
      end
      if start_tick and vim.api.nvim_buf_get_changedtick(buf) ~= start_tick then
        return
      end
      local buffer = require("jiejie.buffer")
      -- Re-locate current line numbers in the buffer so prior hides/edits cannot shift insertion points
      local current_linenr = {}
      local cur_change = nil
      for lnr, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
        local ch = parsers.parse_change(line, lnr)
        if ch then
          cur_change = ch
        elseif cur_change then
          local f = parsers.parse_filename(line, lnr)
          if f then
            local cid = api.get_change_id(cur_change)
            current_linenr[cid] = current_linenr[cid] or {}
            current_linenr[cid][f.filename] = lnr
          end
        end
      end

      local sorted = {}
      for i, item in ipairs(to_show) do
        local cid = api.get_change_id(item.change)
        local lnr = (current_linenr[cid] and current_linenr[cid][item.file.filename]) or item.file.linenr
        table.insert(sorted, { file = item.file, change = item.change, linenr = lnr, res = results[i] })
      end
      table.sort(sorted, function(a, b)
        return a.linenr > b.linenr
      end)
      local notify = lopts.on_notify or vim.notify
      for _, entry in ipairs(sorted) do
        local res = entry.res
        local file = entry.file
        local change = entry.change
        local cid = api.get_change_id(change)
        if res and not get_expanded(buf, cid, file.filename) then
          if res.code ~= 0 then
            notify("Diff failed for " .. file.filename, vim.log.levels.WARN)
          else
            local data = M.extract_diff_lines(res.stdout)
            if not data then
              notify("Diff not available for file " .. file.filename, vim.log.levels.WARN)
            else
              buffer.buf_set_lines(ctx, data, entry.linenr, entry.linenr)
              set_expanded(buf, {
                change_id = cid,
                commit_id = change.commit_id,
                filename = file.filename,
                length = #data,
                lines = data,
              })
            end
          end
        end
      end
      if lopts.on_done then
        lopts.on_done()
      end
    end)
  end)
end

--- Show diff for file
--- @param ctx Context context
--- @param file ModifiedFile File name
--- @param change Change Change data
--- @param opts? { on_done?: fun(), on_notify?: fun(msg: string, level: integer) }
function M.diff_show(ctx, file, change, opts)
  M.diff_show_many(ctx, { { file = file, change = change } }, opts)
end

--- Adjust the displayed number of revisions
--- @param ctx Context context
--- @param file ModifiedFile File name
--- @param change Change Change data
function M.diff_hide(ctx, file, change)
  local api = require("jiejie.api")
  local expanded = get_expanded(ctx.buf or 0, api.get_change_id(change), file.filename)
  if not expanded then
    return
  end
  local buffer = require("jiejie.buffer")
  buffer.buf_set_lines(ctx, {}, file.linenr, file.linenr + expanded.length)
  unset_expanded(ctx.buf or 0, api.get_change_id(change), file.filename)
  return true
end

--- Hide all open inline diffs in the log buffer
--- @param ctx Context context
--- @return integer closed Number of diffs closed
function M.diff_hide_all(ctx)
  local buf = ctx.buf or 0
  if buf ~= 0 and not vim.api.nvim_buf_is_valid(buf) then
    return 0
  end
  local expanded_map = M.get_expanded_map(buf)
  if next(expanded_map) == nil then
    return 0
  end
  local api = require("jiejie.api")
  local buffer = require("jiejie.buffer")
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local to_hide = {}
  local current_change = nil
  for i, line in ipairs(lines) do
    local ch = parsers.parse_change(line, i)
    if ch then
      current_change = ch
    elseif current_change then
      local f = parsers.parse_filename(line, i)
      if f then
        local cid = api.get_change_id(current_change)
        local entry = expanded_map[cid] and expanded_map[cid][f.filename]
        if entry and entry.length and entry.length > 0 then
          table.insert(to_hide, { linenr = i, length = entry.length })
        end
      end
    end
  end
  for idx = #to_hide, 1, -1 do
    local item = to_hide[idx]
    buffer.buf_set_lines(ctx, {}, item.linenr, item.linenr + item.length)
  end
  M.set_expanded_list(buf, {})
  return #to_hide
end

--- Setup diff integration  for current buffer
--- @param ctx Context context
--- @return Context
function M.setup_buffer(ctx)
  --- @class DiffExpansion
  --- @field change_id string ChangeID
  --- @field commit_id? string CommitID at time of diff fetch
  --- @field filename string File name
  --- @field length number Number of lines in diff
  --- @field lines? string[] Cached diff lines
  --- @type table<DiffExpansion>
  local buf = ctx.buf or 0
  if vim.b[buf].jiejie_diff_expansion == nil then
    vim.b[buf].jiejie_diff_expansion = {}
  end
  return ctx
end

return M
