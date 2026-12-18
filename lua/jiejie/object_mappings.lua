local api = require("jiejie.api")
local buffer = require("jiejie.buffer")
local config = require("jiejie.config")
local context = require("jiejie.context")
local parsers = require("jiejie.parsers")

--- Navigation mappings for jiejie:// object buffers (revision blobs and commit views)
local M = {}

--- Open the commit buffer for a blob URL
--- @param ctx Context
--- @param url JiejieURL
function M.open_commit(ctx, url)
  assert(ctx, "Context not provided: ctx")
  assert(url and url.revision, "Revision not provided in URL")
  api.object_edit(ctx, nil, api.construct_dummy_change(url.revision), {
    is_oprev = url.is_oprev,
  })
end

--- Open the parent revision of the current blob or commit buffer
--- @param ctx Context
--- @param url JiejieURL
--- @param count? integer Number of parent steps (defaults to `max(vim.v.count, 1)`)
function M.open_parent(ctx, url, count)
  assert(ctx, "Context not provided: ctx")
  assert(url and url.revision, "Revision not provided in URL")
  local steps = count or math.max(vim.v.count, 1)
  if url.is_oprev then
    local target = api.construct_dummy_change(url.revision .. string.rep("-", steps))
    api.object_edit(ctx, url.path, target, { is_oprev = true })
    return
  end
  if steps > 1 then
    local target = api.construct_dummy_change(url.revision .. string.rep("-", steps))
    api.object_edit(ctx, url.path, target)
    return
  end
  local parents = api.get_adjacent_changes(ctx, api.construct_dummy_change(url.revision))
  if not parents or #parents == 0 then
    vim.notify("No parent revision found for " .. url.revision, vim.log.levels.WARN)
    return
  end
  if #parents == 1 then
    api.object_edit(ctx, url.path, parents[1])
    return
  end
  vim.ui.select(parents, {
    prompt = "Select parent revision",
    format_item = function(ch)
      return api.get_change_id(ch, true) .. (ch.description_first_line and ch.description_first_line ~= "" and (" " .. ch.description_first_line) or "")
    end,
  }, function(choice)
    if choice then
      api.object_edit(ctx, url.path, choice)
    end
  end)
end

--- Open the status log (or oplog for oprev) from an object buffer
--- @param ctx Context
--- @param url JiejieURL
function M.open_log(ctx, url)
  assert(ctx, "Context not provided: ctx")
  local root = (url and url.root) or ctx.root
  local repo_ctx = context.get_context(root) or ctx
  local buf_type = (url and url.is_oprev) and buffer.BUFFER_TYPE.OPLOG or buffer.BUFFER_TYPE.LOG
  api.show_log(repo_ctx, { buffer_type = buf_type })
end

--- Resolve `{ path, hunk }` under cursor in a commit (`jiejie_change` / `jiejie_opchange`) buffer
--- @param buf? number
--- @param lnum? integer
--- @return { path: string, hunk?: Hunk }?
function M.resolve_commit_target(buf, lnum)
  local target_buf = buf or vim.api.nvim_get_current_buf()
  local cursor_line = lnum or vim.api.nvim_win_get_cursor(0)[1]
  local line = vim.fn.getbufoneline(target_buf, cursor_line)

  -- 1. Summary file line (`M path/to/file`)
  local mod_path = line:match("^[MADRC] (.+)$")
  if mod_path then
    local path = mod_path:gsub("{[^=]* => ([^}]*)}", "%1")
    return { path = path }
  end

  -- 2. Diff header or inside a diff hunk: scan upward for hunk & `diff --git`
  local hunk = nil
  local removed_lines = 0
  for i = cursor_line, 1, -1 do
    local l = vim.fn.getbufoneline(target_buf, i)
    if not hunk then
      local parsed_hunk = parsers.parse_hunk(l, i, math.max(cursor_line - i - 1 - removed_lines, 0))
      if parsed_hunk then
        hunk = parsed_hunk
      elseif vim.startswith(l, "-") and not vim.startswith(l, "--- ") then
        removed_lines = removed_lines + 1
      end
    end
    local git_path = l:match("^diff %-%-git a/.+ b/(.+)$")
    if git_path then
      return { path = git_path, hunk = hunk }
    end
  end
  return nil
end

--- Open the file under the cursor from a commit buffer at `url.revision`
--- @param ctx Context
--- @param url JiejieURL
function M.open_file_from_commit(ctx, url)
  assert(ctx, "Context not provided: ctx")
  assert(url and url.revision, "Revision not provided in URL")
  local target = M.resolve_commit_target(ctx.buf)
  if not target or not target.path then
    vim.notify("No file found under cursor", vim.log.levels.WARN)
    return
  end
  api.object_edit(ctx, target.path, api.construct_dummy_change(url.revision), {
    hunk = target.hunk,
  })
end

--- Jump to next/previous pattern match in the current buffer
--- @param pattern string Vim regex pattern
--- @param direction integer `1` for forward, `-1` for backward
--- @return boolean
local function jump_pattern(pattern, direction)
  local steps = math.max(vim.v.count, 1)
  local winid = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(winid)
  local cur_line = vim.api.nvim_win_get_cursor(winid)[1]
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local regex = vim.regex(pattern)
  local target = nil
  local found = 0
  if direction > 0 then
    for i = cur_line + 1, #lines do
      if regex:match_str(lines[i]) then
        found = found + 1
        target = i
        if found >= steps then
          break
        end
      end
    end
  else
    for i = cur_line - 1, 1, -1 do
      if regex:match_str(lines[i]) then
        found = found + 1
        target = i
        if found >= steps then
          break
        end
      end
    end
  end
  if target then
    vim.api.nvim_win_set_cursor(winid, { target, 0 })
    return true
  end
  return false
end

--- Register navigation keymaps on a `jiejie://` object buffer (blob or commit)
--- @param buf number Buffer ID
--- @param url JiejieURL Parsed URL
function M.setup_buffer(buf, url)
  if not buf or not vim.api.nvim_buf_is_valid(buf) or not url or not url.revision then
    return
  end
  local ctx = { root = url.root, buf = buf, workspace = url.workspace }
  local maps = {
    {
      key = "~",
      desc = "Open parent revision",
      fn = function()
        M.open_parent(ctx, url)
      end,
    },
    {
      key = "-",
      desc = "Open status log",
      fn = function()
        M.open_log(ctx, url)
      end,
    },
  }
  if url.path then
    table.insert(maps, {
      key = "C",
      desc = "Open commit for file",
      fn = function()
        M.open_commit(ctx, url)
      end,
    })
  else
    table.insert(maps, {
      key = "<CR>",
      desc = "Open file at this revision",
      fn = function()
        M.open_file_from_commit(ctx, url)
      end,
    })
    table.insert(maps, {
      key = "C",
      desc = "Open status log",
      fn = function()
        M.open_log(ctx, url)
      end,
    })
    table.insert(maps, {
      key = "[c",
      desc = "Previous diff hunk",
      fn = function()
        jump_pattern([[^@@ ]], -1)
      end,
    })
    table.insert(maps, {
      key = "]c",
      desc = "Next diff hunk",
      fn = function()
        jump_pattern([[^@@ ]], 1)
      end,
    })
    table.insert(maps, {
      key = "[m",
      desc = "Previous file",
      fn = function()
        jump_pattern([[^diff --git ]], -1)
      end,
    })
    table.insert(maps, {
      key = "]m",
      desc = "Next file",
      fn = function()
        jump_pattern([[^diff --git ]], 1)
      end,
    })
  end

  for _, m in ipairs(maps) do
    local effective, plugs = config.resolve_mapping_keys("object", m.key)
    for i, key in ipairs(effective) do
      local plug = "<Plug>(jiejie-object-" .. plugs[i] .. ")"
      vim.keymap.set("n", key, plug, { desc = m.desc, nowait = true, buffer = buf })
      vim.keymap.set("n", plug, m.fn, { desc = m.desc, buffer = buf })
    end
  end
end

return M
