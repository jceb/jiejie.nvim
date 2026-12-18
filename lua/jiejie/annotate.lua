local api = require("jiejie.api")
local buffer = require("jiejie.buffer")
local config = require("jiejie.config")
local jujutsu = require("jiejie.jujutsu")
local parsers = require("jiejie.parsers")

--- File annotate (blame) view
local M = {}

--- Template for `jj file annotate -T ...`
M.template =
  [[commit.change_id().shortest(8) ++ "\t" ++ commit.change_id() ++ "\t" ++ commit.commit_id() ++ "\t" ++ commit.author().email().local() ++ "\t" ++ commit.committer().timestamp().local().format("%Y-%m-%d %H:%M") ++ "\t" ++ line_number ++ "\n"]]

local MAX_AUTHOR_WIDTH = 12

--- @type table<number, {blame_win: number, blame_buf: number, saved_opts: table}>
local src_to_blame = {}

--- Format parsed annotate entries into aligned display lines
--- @param entries AnnotateLine[]
--- @return string[] lines
--- @return number max_width
function M.format_lines(entries)
  local max_id_len = 8
  local max_author_len = 0
  local max_lineno_len = 1

  for _, e in ipairs(entries) do
    max_id_len = math.max(max_id_len, #e.id_short)
    max_author_len = math.max(max_author_len, vim.fn.strdisplaywidth(e.author))
    max_lineno_len = math.max(max_lineno_len, #tostring(e.line_number))
  end

  local author_width = math.min(max_author_len, MAX_AUTHOR_WIDTH)
  local lines = {}
  local max_width = 0

  for _, e in ipairs(entries) do
    local id_col = e.id_short .. string.rep(" ", max_id_len - #e.id_short)
    local author = e.author
    if vim.fn.strdisplaywidth(author) > author_width then
      author = vim.fn.strcharpart(author, 0, math.max(author_width - 1, 0)) .. "…"
    end
    local author_pad = math.max(author_width - vim.fn.strdisplaywidth(author), 0)
    local author_col = author .. string.rep(" ", author_pad)
    local lineno_str = tostring(e.line_number)
    local lineno_col = string.rep(" ", max_lineno_len - #lineno_str) .. lineno_str
    local rendered = author_width > 0 and string.format("%s %s %s %s", id_col, author_col, e.date, lineno_col)
      or string.format("%s %s %s", id_col, e.date, lineno_col)
    table.insert(lines, rendered)
    max_width = math.max(max_width, vim.fn.strdisplaywidth(rendered))
  end

  return lines, max_width
end

--- Close any open `jiejie_change` preview windows in the current tab
local function close_preview_windows()
  for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.wo[winid].previewwindow then
      local bufid = vim.api.nvim_win_get_buf(winid)
      if vim.bo[bufid].filetype == "jiejie_change" then
        vim.api.nvim_win_close(winid, true)
      end
    end
  end
end

--- Restore saved window options on the source window
--- @param src_win number
local function restore_src_win(src_win)
  local state = src_to_blame[src_win]
  if not state then
    return
  end
  src_to_blame[src_win] = nil
  if vim.api.nvim_win_is_valid(src_win) and state.saved_opts then
    vim.wo[src_win].scrollbind = state.saved_opts.scrollbind
    vim.wo[src_win].cursorbind = state.saved_opts.cursorbind
    vim.wo[src_win].wrap = state.saved_opts.wrap
    vim.wo[src_win].foldenable = state.saved_opts.foldenable
  end
end

--- Build a dummy Change object for `api.object_edit` from an AnnotateLine
--- @param entry AnnotateLine
--- @return Change
local function entry_to_change(entry)
  ---@diagnostic disable-next-line: missing-fields
  return {
    id = entry.id,
    id_short = entry.id_short,
    commit_id = entry.commit_id,
    current_working_copy = false,
  }
end

--- Setup buffer-local keymaps for an annotate buffer
--- @param ctx Context
--- @param blame_buf number
--- @param blame_win number
--- @param src_win number
--- @param file_path string
--- @param revision? string
local function setup_mappings(ctx, blame_buf, blame_win, src_win, file_path, revision)
  local function current_entry()
    local lnum = vim.api.nvim_win_get_cursor(0)[1]
    local entries = vim.b[blame_buf].jiejie_annotate_entries or {}
    local entry = entries[lnum]
    if not entry then
      vim.notify("No annotation found on current line", vim.log.levels.WARN)
      return nil
    end
    return entry
  end

  local function open_commit_from_src(edit_cmd)
    local entry = current_entry()
    if not entry then
      return
    end
    if vim.api.nvim_win_is_valid(src_win) then
      vim.api.nvim_set_current_win(src_win)
    end
    api.object_edit(ctx, nil, entry_to_change(entry), { edit_cmd = edit_cmd })
  end

  local maps = {
    {
      key = "<CR>",
      desc = "Open commit for current line",
      fn = function()
        local entry = current_entry()
        if not entry then
          return
        end
        if vim.api.nvim_win_is_valid(blame_win) then
          vim.api.nvim_win_close(blame_win, true)
        end
        restore_src_win(src_win)
        if vim.api.nvim_win_is_valid(src_win) then
          vim.api.nvim_set_current_win(src_win)
        end
        api.object_edit(ctx, nil, entry_to_change(entry))
      end,
    },
    {
      key = "o",
      desc = "Open commit in horizontal split",
      fn = function()
        open_commit_from_src(api.SPLIT_DIRECTION_FN[api.SPLIT_DIRECTION.horizontal])
      end,
    },
    {
      key = "gO",
      desc = "Open commit in vertical split",
      fn = function()
        open_commit_from_src(api.SPLIT_DIRECTION_FN[api.SPLIT_DIRECTION.vertical])
      end,
    },
    {
      key = "O",
      desc = "Open commit in new tab",
      fn = function()
        open_commit_from_src(api.SPLIT_DIRECTION_FN[api.SPLIT_DIRECTION.tab])
      end,
    },
    {
      key = "K",
      desc = "Preview commit",
      fn = function()
        local entry = current_entry()
        if not entry then
          return
        end
        api.object_edit(ctx, nil, entry_to_change(entry), { edit_cmd = vim.cmd.pedit })
      end,
    },
    {
      key = "yc",
      desc = "Copy change ID",
      fn = function()
        local entry = current_entry()
        if not entry then
          return
        end
        local reg = vim.v.register
        vim.fn.setreg(reg, entry.id_short)
        vim.notify("Yanked change id " .. entry.id_short .. (reg ~= '"' and ' into "' .. reg or ""), vim.log.levels.INFO)
      end,
    },
    {
      key = "yC",
      desc = "Copy commit ID",
      fn = function()
        local entry = current_entry()
        if not entry then
          return
        end
        local reg = vim.v.register
        vim.fn.setreg(reg, entry.commit_id)
        vim.notify("Yanked commit id " .. entry.commit_id .. (reg ~= '"' and ' into "' .. reg or ""), vim.log.levels.INFO)
      end,
    },
    {
      key = "R",
      desc = "Reload annotations",
      fn = function()
        M.open(ctx, file_path, { revision = revision, src_win = src_win })
      end,
    },
    {
      key = "gq",
      desc = "Close preview",
      fn = function()
        close_preview_windows()
      end,
    },
    {
      key = "q",
      desc = "Close annotate window",
      fn = function()
        close_preview_windows()
        if vim.api.nvim_win_is_valid(blame_win) then
          vim.api.nvim_win_close(blame_win, true)
        end
      end,
    },
    {
      key = "g?",
      desc = "Show annotate help",
      fn = function()
        vim.cmd.h("jiejie-annotate-maps")
      end,
    },
  }

  local used_keys = { n = {}, x = {} }
  for _, m in ipairs(maps) do
    local effective = config.resolve_mapping_keys("annotate", m.key)
    for _, key in ipairs(effective) do
      used_keys.n[key] = true
      if #key > 1 and not vim.startswith(key, "<") then
        used_keys.n[key:sub(1, 1)] = true
      end
    end
  end
  for _, mode in ipairs({ "n", "x" }) do
    for _, key in ipairs({ "a", "A", "c", "C", "d", "D", "i", "I", "r", "R", "s", "S", "x", "X", "p", "P" }) do
      if not used_keys[mode][key] then
        vim.keymap.set(mode, key, "<Nop>", { buffer = blame_buf })
      end
    end
  end

  for _, m in ipairs(maps) do
    local effective, plugs = config.resolve_mapping_keys("annotate", m.key)
    for i, key in ipairs(effective) do
      local plug = "<Plug>(jiejie-annotate-" .. plugs[i] .. ")"
      vim.keymap.set("n", key, plug, { desc = m.desc, nowait = true, buffer = blame_buf })
      vim.keymap.set("n", plug, m.fn, { desc = m.desc, buffer = blame_buf })
    end
  end
end

--- Open a scrollbound `jj file annotate` (blame) window alongside a file buffer
--- @param ctx Context Jujutsu context
--- @param file_path string Repository-relative file path
--- @param opts? {revision?: string, src_win?: number}
function M.open(ctx, file_path, opts)
  assert(ctx, "Context not provided: ctx")
  assert(file_path and file_path ~= "", "File path not provided")
  local lopts = opts or {}
  local src_win = lopts.src_win or vim.api.nvim_get_current_win()
  local revision = lopts.revision

  local cli_args = { "annotate", "-T", M.template }
  if revision and revision ~= "" then
    table.insert(cli_args, "-r")
    table.insert(cli_args, revision)
  end
  table.insert(cli_args, file_path)

  jujutsu.cli(ctx, "file", {
    args = cli_args,
    notify_on_failure = true,
    error_on_failure = false,
    on_exit = vim.schedule_wrap(function(out)
      if out.code ~= 0 then
        vim.notify("jj file annotate failed:\n" .. (out.stderr or ""), vim.log.levels.ERROR)
        return
      end
      if not vim.api.nvim_win_is_valid(src_win) then
        return
      end

      local raw_lines = vim.split(out.stdout, "\n", { plain = true })
      if raw_lines[#raw_lines] == "" then
        raw_lines[#raw_lines] = nil
      end

      --- @type AnnotateLine[]
      local entries = {}
      for _, line in ipairs(raw_lines) do
        local parsed = parsers.parse_annotate_line(line)
        if parsed then
          table.insert(entries, parsed)
        end
      end

      if #entries == 0 then
        vim.notify("No annotations found for " .. file_path, vim.log.levels.WARN)
        return
      end

      local rendered_lines, max_width = M.format_lines(entries)
      local width = math.max(max_width + 1, 20)

      -- Reuse existing blame window if already open for src_win
      local existing = src_to_blame[src_win]
      local is_reload = existing and vim.api.nvim_win_is_valid(existing.blame_win) and vim.api.nvim_buf_is_valid(existing.blame_buf)
      local blame_win, blame_buf, saved_opts

      if is_reload then
        blame_win = existing.blame_win
        blame_buf = existing.blame_buf
        saved_opts = existing.saved_opts
        vim.api.nvim_win_set_width(blame_win, width)
      else
        saved_opts = {
          scrollbind = vim.wo[src_win].scrollbind,
          cursorbind = vim.wo[src_win].cursorbind,
          wrap = vim.wo[src_win].wrap,
          foldenable = vim.wo[src_win].foldenable,
        }

        blame_buf = vim.api.nvim_create_buf(false, true)
        vim.bo[blame_buf].buftype = "nofile"
        vim.bo[blame_buf].bufhidden = "wipe"
        vim.bo[blame_buf].swapfile = false
        vim.bo[blame_buf].buflisted = false

        local buf_name = "jiejie-annotate://" .. file_path .. (revision and ("@" .. revision) or "")
        pcall(vim.api.nvim_buf_set_name, blame_buf, buf_name)

        local view = vim.api.nvim_win_call(src_win, function()
          return vim.fn.winsaveview()
        end)

        vim.api.nvim_set_current_win(src_win)
        vim.cmd("leftabove vertical " .. width .. "split")
        blame_win = vim.api.nvim_get_current_win()
        vim.api.nvim_win_set_buf(blame_win, blame_buf)

        -- Set window options on both windows for aligned scrollbind
        vim.wo[src_win].wrap = false
        vim.wo[src_win].foldenable = false
        vim.wo[src_win].scrollbind = true
        vim.wo[src_win].cursorbind = true

        vim.wo[blame_win].wrap = false
        vim.wo[blame_win].foldenable = false
        vim.wo[blame_win].number = false
        vim.wo[blame_win].relativenumber = false
        vim.wo[blame_win].signcolumn = "no"
        vim.wo[blame_win].foldcolumn = "0"
        vim.wo[blame_win].list = false
        vim.wo[blame_win].winfixwidth = true
        vim.wo[blame_win].scrollbind = true
        vim.wo[blame_win].cursorbind = true

        src_to_blame[src_win] = {
          blame_win = blame_win,
          blame_buf = blame_buf,
          saved_opts = saved_opts,
        }

        vim.api.nvim_create_autocmd("WinClosed", {
          pattern = tostring(blame_win),
          once = true,
          callback = function()
            restore_src_win(src_win)
          end,
        })
        vim.api.nvim_create_autocmd("WinClosed", {
          pattern = tostring(src_win),
          once = true,
          callback = function()
            src_to_blame[src_win] = nil
          end,
        })

        -- Sync topline and cursor after populating lines below
        vim.schedule(function()
          if not vim.api.nvim_win_is_valid(blame_win) or not vim.api.nvim_win_is_valid(src_win) then
            return
          end
          local line_count = vim.api.nvim_buf_line_count(blame_buf)
          local lnum = math.min(view.lnum, math.max(line_count, 1))
          local topline = math.min(view.topline, math.max(line_count, 1))
          vim.api.nvim_win_call(blame_win, function()
            vim.fn.winrestview({ topline = topline, lnum = lnum, col = 0 })
          end)
          vim.api.nvim_win_call(src_win, function()
            vim.fn.winrestview({ topline = topline, lnum = lnum })
          end)
          vim.cmd.syncbind()
        end)
      end

      vim.b[blame_buf].jiejie_annotate_entries = entries
      vim.bo[blame_buf].modifiable = true
      vim.bo[blame_buf].readonly = false
      vim.api.nvim_buf_set_lines(blame_buf, 0, -1, false, rendered_lines)
      vim.bo[blame_buf].modified = false
      vim.bo[blame_buf].readonly = true
      vim.bo[blame_buf].modifiable = false
      if not is_reload then
        setup_mappings(ctx, blame_buf, blame_win, src_win, file_path, revision)
        vim.bo[blame_buf].filetype = "jiejie_annotate"
        buffer.register_which_key_groups(blame_buf, {
          { key = "g", group = "Open / Help", trigger = false },
          { key = "y", group = "Yank / Copy", trigger = false },
        })
      end

      if vim.api.nvim_win_is_valid(blame_win) then
        vim.api.nvim_set_current_win(blame_win)
      end
    end),
  })
end

return M
