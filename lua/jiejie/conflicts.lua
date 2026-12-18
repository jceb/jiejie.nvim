local api = require("jiejie.api")
local jujutsu = require("jiejie.jujutsu")
local log_diff = require("jiejie.log_diff")

--- Conflict resolution workflow (list conflicts, conflict-marker navigation, 3-way merge view)
local M = {}

--- Pattern matching Jujutsu (`<<<<<<< Conflict ...`) and Git (`<<<<<<< ...`) conflict start markers
M.CONFLICT_START_PATTERN = [[^<<<<<<<\%( \|$\)]]

--- Parse `jj resolve --list` output into structured conflict entries
--- @param stdout? string
--- @return { path: string, description: string }[]
function M.parse_resolve_list(stdout)
  local entries = {}
  for _, line in ipairs(vim.split(stdout or "", "\n", { trimempty = true })) do
    local path, desc = line:match("^(.-)%s%s+(.+)$")
    if not path then
      path = vim.trim(line)
      desc = "Conflict"
    else
      path = vim.trim(path)
      desc = vim.trim(desc)
    end
    if path ~= "" then
      table.insert(entries, { path = path, description = desc })
    end
  end
  return entries
end

--- Find all 1-based line numbers of conflict start markers in a buffer
--- @param buf? number Buffer ID (defaults to current buffer)
--- @return integer[]
function M.find_conflict_lines(buf)
  local target_buf = buf or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(target_buf) then
    return {}
  end
  local result = {}
  local regex = vim.regex(M.CONFLICT_START_PATTERN)
  for lnr, line in ipairs(vim.api.nvim_buf_get_lines(target_buf, 0, -1, false)) do
    if regex:match_str(line) then
      table.insert(result, lnr)
    end
  end
  return result
end

--- Jump to the next (`direction > 0`) or previous (`direction < 0`) conflict marker in the current window
--- @param direction integer `1` for next (`]x`), `-1` for previous (`[x`)
--- @param count? integer Number of conflicts to jump (defaults to `max(vim.v.count, 1)`)
--- @return integer? target_line
function M.jump_conflict(direction, count)
  local steps = count or math.max(vim.v.count, 1)
  local winid = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(winid)
  local cur_line = vim.api.nvim_win_get_cursor(winid)[1]
  local conflicts = M.find_conflict_lines(buf)
  if #conflicts == 0 then
    return nil
  end
  local target = nil
  if direction > 0 then
    local found = 0
    for _, lnr in ipairs(conflicts) do
      if lnr > cur_line then
        found = found + 1
        target = lnr
        if found >= steps then
          break
        end
      end
    end
  else
    local found = 0
    for i = #conflicts, 1, -1 do
      local lnr = conflicts[i]
      if lnr < cur_line then
        found = found + 1
        target = lnr
        if found >= steps then
          break
        end
      end
    end
  end
  if target then
    vim.api.nvim_win_set_cursor(winid, { target, 0 })
  end
  return target
end

--- Register `[x` and `]x` conflict-marker navigation mappings on a buffer
--- @param buf number Buffer ID
function M.setup_conflict_mappings(buf)
  if not buf or not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  vim.keymap.set("n", "<Plug>(jiejie-conflict-prev)", function()
    if not M.jump_conflict(-1) then
      vim.notify("No previous conflict marker", vim.log.levels.INFO)
    end
  end, { buffer = buf, desc = "Previous conflict marker" })
  vim.keymap.set("n", "<Plug>(jiejie-conflict-next)", function()
    if not M.jump_conflict(1) then
      vim.notify("No next conflict marker", vim.log.levels.INFO)
    end
  end, { buffer = buf, desc = "Next conflict marker" })
  vim.keymap.set("n", "[x", "<Plug>(jiejie-conflict-prev)", { buffer = buf, nowait = true, desc = "Previous conflict marker" })
  vim.keymap.set("n", "]x", "<Plug>(jiejie-conflict-next)", { buffer = buf, nowait = true, desc = "Next conflict marker" })
end

--- Find all 1-based conflict marker line numbers in a file on disk (defaults to `{ 1 }` if none found)
--- @param abs_path string
--- @return integer[]
local function find_file_conflict_lines(abs_path)
  local ok, lines = pcall(vim.fn.readfile, abs_path)
  if not ok or type(lines) ~= "table" then
    return { 1 }
  end
  local result = {}
  local regex = vim.regex(M.CONFLICT_START_PATTERN)
  for lnr, line in ipairs(lines) do
    if regex:match_str(line) then
      table.insert(result, lnr)
    end
  end
  return #result > 0 and result or { 1 }
end

--- Populate quickfix (or location list) with conflicted files from `jj resolve --list`
--- @param ctx Context
--- @param opts? {revision?: string, file?: string, jump?: boolean, location_list?: boolean, on_done?: fun(entries: table[])}
function M.list_conflicts(ctx, opts)
  assert(ctx, "Context not provided: ctx")
  local lopts = opts or {}
  local args = { "--list" }
  if lopts.revision and lopts.revision ~= "" then
    vim.list_extend(args, { "-r", lopts.revision })
  end
  if lopts.file and lopts.file ~= "" then
    table.insert(args, lopts.file)
  end
  jujutsu.cli(ctx, "resolve", {
    args = args,
    error_on_failure = false,
    notify_on_failure = false,
    on_exit = vim.schedule_wrap(function(out)
      if not out then
        return
      end
      if out.code ~= 0 then
        local msg = vim.trim(out.stderr or "")
        if msg:find("No conflicts found", 1, true) then
          vim.notify("No conflicts found", vim.log.levels.INFO)
          if lopts.on_done then
            lopts.on_done({})
          end
          return
        end
        vim.notify("Failed to list conflicts:\n" .. msg, vim.log.levels.ERROR)
        return
      end
      local entries = M.parse_resolve_list(out.stdout)
      if lopts.file and lopts.file ~= "" then
        entries = vim.tbl_filter(function(e)
          return e.path == lopts.file
        end, entries)
      end
      if #entries == 0 then
        vim.notify("No conflicts found", vim.log.levels.INFO)
        if lopts.on_done then
          lopts.on_done({})
        end
        return
      end
      local qf_items = {}
      for _, entry in ipairs(entries) do
        local abs_path = vim.fs.joinpath(ctx.root, entry.path)
        local lnums = find_file_conflict_lines(abs_path)
        for idx, lnr in ipairs(lnums) do
          local text = #lnums > 1 and string.format("[%d/%d] %s", idx, #lnums, entry.description) or entry.description
          table.insert(qf_items, {
            filename = abs_path,
            lnum = lnr,
            col = 1,
            text = text,
          })
        end
      end
      if lopts.location_list then
        vim.fn.setloclist(0, {}, "r", { title = "Jiejie Conflicts", items = qf_items })
        if lopts.jump ~= false then
          api.focus_non_log_win()
          vim.cmd.lopen()
          vim.cmd.lfirst()
        else
          vim.notify("Loaded " .. #qf_items .. " conflict(s) into location list", vim.log.levels.INFO)
        end
      else
        vim.fn.setqflist({}, "r", { title = "Jiejie Conflicts", items = qf_items })
        if lopts.jump ~= false then
          api.focus_non_log_win()
          vim.cmd.copen()
          vim.cmd.cfirst()
        else
          vim.notify("Loaded " .. #qf_items .. " conflict(s) into quickfix list", vim.log.levels.INFO)
        end
      end
      if lopts.on_done then
        lopts.on_done(entries)
      end
    end),
  })
end

--- Open a 3-way merge view (`ours | working copy | theirs`) for a conflicted file,
--- or run `jj resolve` in an interactive terminal when `opts.external` is true.
--- @param ctx Context
--- @param file_path string Repository-relative file path
--- @param opts? {change?: Change, external?: boolean, in_current_tab?: boolean}
function M.resolve(ctx, file_path, opts)
  assert(ctx, "Context not provided: ctx")
  assert(file_path and file_path ~= "", "File path not provided")
  local lopts = opts or {}
  local change = lopts.change or api.construct_dummy_change("@")

  if lopts.external then
    local args = { "-r", api.get_change_id(change), file_path }
    jujutsu.term(ctx, "resolve", {
      args = args,
      on_exit = api.reload_or_error(ctx, "resolve " .. table.concat(args, " "), {
        on_notify = vim.notify,
      }),
    })
    return
  end

  local ancestors = api.get_adjacent_changes(ctx, change)
  if #ancestors == 0 then
    vim.notify("No parent revisions found for " .. file_path, vim.log.levels.WARN)
    return
  end

  vim.cmd.diffoff({ bang = true })
  log_diff.diff_close(ctx)

  local cur_ft = vim.bo[vim.api.nvim_get_current_buf()].filetype
  if cur_ft == "jiejie" or cur_ft == "jiejie_oplog" or cur_ft == "jiejie_evolog" or cur_ft == "jiejie_annotate" or cur_ft == "qf" then
    api.focus_non_log_win()
  end

  local enable_diff = function(winid, label)
    if not winid or not vim.api.nvim_win_is_valid(winid) then
      return
    end
    local winnr = vim.api.nvim_win_get_number(winid)
    vim.cmd.windo({ range = { winnr }, args = { "diffthis" } })
    local buf = vim.api.nvim_win_get_buf(winid)
    log_diff.setup_diff_mappings(buf, ctx)
    log_diff.diff_mark(ctx, { winid = winid })
    if label then
      vim.wo[winid].winbar = label
    end
  end

  -- Left pane (diff window 1 / d1o): first parent ("ours")
  local ours = ancestors[1]
  api.object_edit(ctx, file_path, ours, {
    edit_cmd = vim.cmd.e,
    callback = function(winid)
      enable_diff(winid, "[ours d1o] " .. api.get_change_id(ours, true) .. " " .. file_path)
    end,
  })

  -- Center pane (diff window 2 / writable working copy)
  local center_win
  api.object_edit(ctx, file_path, change, {
    edit_cmd = function(fname)
      vim.cmd("rightbelow vsplit " .. fname)
    end,
    callback = function(winid)
      center_win = winid
      enable_diff(winid, "[merge] " .. file_path)
      local buf = vim.api.nvim_win_get_buf(winid)
      M.setup_conflict_mappings(buf)
    end,
  })
  center_win = center_win or vim.api.nvim_get_current_win()
  enable_diff(center_win, "[merge] " .. file_path)
  M.setup_conflict_mappings(vim.api.nvim_win_get_buf(center_win))

  -- Right pane(s) (diff window 3 / d3o): second parent ("theirs") and any additional merge parents
  for idx = 2, #ancestors do
    local side = ancestors[idx]
    local tag = idx == 2 and ("theirs d" .. (idx + 1) .. "o") or ("parent" .. idx .. " d" .. (idx + 1) .. "o")
    api.object_edit(ctx, file_path, side, {
      edit_cmd = function(fname)
        vim.cmd("rightbelow vsplit " .. fname)
      end,
      callback = function(winid)
        enable_diff(winid, "[" .. tag .. "] " .. api.get_change_id(side, true) .. " " .. file_path)
      end,
    })
  end

  -- Focus the writable center working-copy window and jump to the first conflict marker
  if vim.api.nvim_win_is_valid(center_win) then
    vim.api.nvim_set_current_win(center_win)
    local first_conflict = M.find_conflict_lines(vim.api.nvim_win_get_buf(center_win))[1]
    if first_conflict then
      vim.api.nvim_win_set_cursor(center_win, { first_conflict, 0 })
    end
  end
end

return M
