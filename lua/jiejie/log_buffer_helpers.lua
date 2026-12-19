local context = require("jiejie.context")
local parsers = require("jiejie.parsers")
local api = require("jiejie.api")
local jujutsu = require("jiejie.jujutsu")
local config = require("jiejie.config")

--- Opeations that help with extracting data from the status log buffer
local M = {}

--- @class WithArgs
--- @field ctx Context Context
--- @field count? number Count if supplied to key press
--- @field cur_change? Change Current change
--- @field pos_change? Change Change at position
--- @field src_change? Change Source change
--- @field dst_change? Change Destination change
--- @field dst_changes? Change[] Destination changes
--- @field file? ModifiedFile Modified file
--- @field cur_file? ModifiedFile Modified file
--- @field hunk? Hunk Hunk that has been found
--- @field bookmark? BookmarkTag Bookmark
--- @field bookmarks? BookmarkTag[] Selection of bookmarks to choose from
--- @field remote? string Git remote
--- @field tag? BookmarkTag Tag
--- @field tags? BookmarkTag[] Selection of tags to choose from - opts.tags must be set for tags to be used
--- @field force? boolean Sets force
--- @field view? LogView Log view
--- @field workspace? Workspace Workspace
--- @field visual? boolean True when invoked from visual mode
--- @field changes? Change[] Changes selected in visual mode
--- @field files? ModifiedFile[] Files selected in visual mode (each with .change set)
--- @field single_change? Change Single owning change if all selected files belong to one commit

--- @class WithOpts
--- @field err_notify? boolean Send notification is change is not found
--- @field err_continue? boolean Continue execution callback execution on error
--- @field args_key? string Argument key that the change is stored at

--- Adjust the displayed number of revisions
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts | {negate?: boolean} Options
--- - negate Negate count or pass it on as received
function M.with_count(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    local count = vim.v.count ~= 0 and vim.v.count or 1
    return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "count"] = (lopts.negate and -1 or 1) * count }))
  end
end

--- Add force to arguments
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts Options
--- @return function
function M.with_force(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "force"] = true }))
  end
end

--- Request a specific git remote
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts | {prompt?: string} Options
--- - prompt Prompt string
--- - tags Handle tags instead of bookmarks
--- @return function
function M.with_remote(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    assert(largs.ctx, "Context not provided: ctx")
    local prompt = lopts.prompt or "Select remote: "
    jujutsu.cli(largs.ctx, "git", {
      args = { "remote", "list" },
      on_exit = vim.schedule_wrap(function(out)
        local remotes = {}
        for _, line in ipairs(vim.split(out.stdout or "", "\n")) do
          local elems = vim.split(line, " ")
          if #elems == 2 then
            remotes = vim.list_extend(remotes, { { name = elems[1], url = elems[2] } })
          end
        end
        if #remotes == 0 then
          vim.notify("No remotes found.", vim.log.levels.WARN)
          return
        end
        if #remotes == 1 and not lopts.always_prompt then
          fn(vim.tbl_extend("force", largs, {
            [lopts.args_key or "remote"] = remotes[1].name,
            remote_url = remotes[1].url,
          }))
        else
          vim.ui.select(remotes, {
            prompt = prompt,
            format_item = function(item)
              return item.name .. " " .. item.url
            end,
          }, function(remote, _)
            if not remote and not lopts.err_continue then
              if lopts.err_notify or lopts.err_notify == nil then
                vim.notify("Selection failed.", vim.log.levels.WARN)
              end
              return
            end
            if not remote then
              fn(largs)
            else
              fn(vim.tbl_extend("force", largs, {
                [lopts.args_key or "remote"] = remote.name,
                remote_url = remote.url,
              }))
            end
          end)
        end
      end),
    })
  end
end

--- Request a workspace from `jj workspace list`
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts | {prompt?: string} Options
--- - prompt Prompt string
--- @return function
function M.with_workspace(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    assert(largs.ctx, "Context not provided: ctx")
    local prompt = lopts.prompt or "Select workspace: "
    api.workspace_list(largs.ctx, function(workspaces)
      if #workspaces == 0 then
        vim.notify("No workspaces found.", vim.log.levels.WARN)
        return
      end
      vim.ui.select(workspaces, {
        prompt = prompt,
        format_item = function(item)
          return item.name
            .. (item.id_short and (" (" .. item.id_short .. ")") or "")
            .. (item.description_first_line and (" " .. item.description_first_line) or "")
            .. (" [" .. (item.root or "") .. "]")
        end,
      }, function(ws, _)
        if not ws and not lopts.err_continue then
          if lopts.err_notify or lopts.err_notify == nil then
            vim.notify("Selection failed.", vim.log.levels.WARN)
          end
          return
        end
        if not ws then
          fn(largs)
        else
          fn(vim.tbl_extend("force", largs, { [lopts.args_key or "workspace"] = ws }))
        end
      end)
    end, { on_notify = vim.notify })
  end
end

--- Provide repository context
--- @param root string Root directory of repository
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts Options
--- @return function
function M.with_context(root, fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    local ctx = context.get_context(root)
    assert(ctx, "Couldn't establish context")
    ctx.buf = vim.api.nvim_get_current_buf()
    return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "ctx"] = ctx }))
  end
end

--- Retrieve data about the change that the cursor is on
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts Options
--- @return function
function M.with_change_at_position(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    assert(largs.ctx, "Context not provided: ctx")
    local winid = vim.api.nvim_get_current_win()
    local bufid = vim.api.nvim_win_get_buf(winid)
    if bufid ~= largs.ctx.buf then
      -- somehow the incorrect window/buffer is being edited
      return
    end
    local linenr = vim.api.nvim_win_get_cursor(winid)[1]
    local line = vim.fn.getbufoneline(largs.ctx.buf, linenr)
    local change = parsers.parse_change(line, linenr)
    if change == nil and not lopts.err_continue then
      if lopts.err_notify or lopts.err_notify == nil then
        vim.notify("No change data found.", vim.log.levels.WARN)
      end
    else
      return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "src_change"] = change }))
    end
  end
end

--- Request a target change ID
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts | {default_target?: string} Options
--- - default_target Default target change
--- @return function
function M.with_target_change(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    assert(largs.ctx, "Context not provided: ctx")
    local change_prompt = lopts.default_target and lopts.default_target ~= "" and (" (" .. lopts.default_target .. ")")
      or (not lopts.default_target and " (@-)")
      or ""
    vim.ui.input({ prompt = "Target change(s)" .. change_prompt .. ": " }, function(target)
      if not target and not lopts.err_continue then
        if lopts.err_notify or lopts.err_notify == nil then
          vim.notify("Target change ID nil.", vim.log.levels.WARN)
        end
        return
      end
      if lopts.default_target and (not target or target == "") then
        target = lopts.default_target
      end
      if not target or target == "" then
        fn(largs)
      else
        local targets = vim.split(target, " ", { trimempty = true })
        local log_template = require("jiejie.log").template
        local resolved_changes = {}
        for _, t in ipairs(targets) do
          local res = jujutsu.cli(largs.ctx, "log", {
            args = { "--no-graph", "-T", log_template, "-r", t },
            error_on_failure = false,
          })
          if not res or res.code ~= 0 then
            if not lopts.err_continue then
              if lopts.err_notify or lopts.err_notify == nil then
                vim.notify("Target change not found: " .. t, vim.log.levels.ERROR)
              end
              return
            end
            table.insert(resolved_changes, { id = t, id_short = t })
          else
            local parsed
            for _, line in ipairs(vim.split(res.stdout or "", "\n", { trimempty = true })) do
              parsed = parsers.parse_change(line, 0)
              if parsed then
                break
              end
            end
            table.insert(resolved_changes, parsed or { id = t, id_short = t })
          end
        end
        local _opts = { [lopts.args_key or "dst_change"] = resolved_changes[1] }
        if #resolved_changes > 1 then
          _opts["dst_changes"] = resolved_changes
        end
        fn(vim.tbl_extend("force", largs, _opts))
      end
    end)
  end
end

--- Request a bookmark
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts | {prompt?: string, tags?: boolean} Options
--- - prompt Prompt string
--- - tags Handle tags instead of bookmarks
--- @return function
function M.with_bookmark_or_tag(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    assert(largs.ctx, "Context not provided: ctx")
    local title = lopts.tags and "tag" or "bookmark"
    local bts = lopts.tags and largs.tags or largs.bookmarks
    local prompt = lopts.prompt or (bts and ("Select " .. title .. ": ") or ("Enter " .. title .. " name: "))
    if bts then
      if #bts == 1 then
        fn(vim.tbl_extend("force", largs, { [lopts.args_key or (lopts.tags and "tag" or "bookmark")] = bts[1] }))
      else
        vim.ui.select(bts, {
          prompt = prompt,
          format_item = function(item)
            return item.name
              .. (item.remote and item.remote ~= "" and item.remote ~= "git" and ("@" .. item.remote) or "")
              .. (item.id_short ~= "" and (" (" .. item.id_short .. ")") or item.id and (" (" .. item.id .. ")") or "")
              .. (not item.tracked and item.remote and item.remote ~= "" and " *untracked*" or "")
              .. (item.description_first_line and (" " .. item.description_first_line) or "")
          end,
        }, function(bt, _)
          if not bt and not lopts.err_continue then
            if lopts.err_notify or lopts.err_notify == nil then
              vim.notify("Selection failed.", vim.log.levels.WARN)
            end
            return
          end
          if not bt then
            fn(largs)
          else
            fn(vim.tbl_extend("force", largs, { [lopts.args_key or (lopts.tags and "tag" or "bookmark")] = bt }))
          end
        end)
      end
    else
      vim.ui.input({ prompt = prompt }, function(bt)
        if not bt and not lopts.err_continue then
          if lopts.err_notify or lopts.err_notify == nil then
            vim.notify("Input canceled.", vim.log.levels.WARN)
          end
          return
        end
        if bt == "" then
          fn(largs)
        else
          fn(vim.tbl_extend("force", largs, { [lopts.args_key or (lopts.tags and "tag" or "bookmark")] = { name = bt } }))
        end
      end)
    end
  end
end

--- Retrieve bookmarks or tags
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts | {remote?: boolean, tracked?: boolean, tags?: boolean, src_change?: Change, limit_to_change?: boolean, limit_to_branch?: boolean} Options
--- - tags: List tags instead of bookmarks
--- - remote: If set to nil, consider local and remote bookmarks, if set to false, only consider local bookmarks, if set to true, only consider remote bookmarks
--- - tracked: If set to nil, consider untracked and tracked bookmarks, if set to false, only consider untracked bookmarks, if set to true, only consider tracked bookmarks
--- - src_change: Anchor point for bookmark selection, if missing, consider bookmarks on all (::) commits
--- - limit_to_change: Limits bookmark search to the current change
--- - limit_to_branch: Limits bookmark search to the current branch (::@- | @+::)
--- @return function
function M.with_bookmarks_or_tags(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    assert(largs.ctx, "Context not provided: ctx")
    local cmd = lopts.tags and "tag" or "bookmark"
    local _args = {
      "list",
      "--sort",
      "committer-date-,name",
      "-T",
      [[name ++ "†" ++ tracked ++ "‡" ++ present ++ "⌠" ++ remote ++ "⌡" ++ if(normal_target, normal_target.change_id()) ++ "∫" ++ if(normal_target, normal_target.change_id().short()) ++ "∬" ++ if(normal_target, normal_target.description().first_line()) ++ "∮" ++ if(normal_target, normal_target.commit_id()) ++ "\n"]],
      "--all-remotes", -- always list all bookmarks. They'll be sorted later on
    }
    -- if lopts.remote == true then
    --   _args = vim.list_extend(_args, {
    --     "--all-remotes",
    --   })
    -- end
    local excluded_revset = config.get().excluded_revset
    if not lopts.tags and lopts.remote ~= true then
      if lopts.remote ~= true or lopts.limit_to_change or lopts.limit_to_branch then
        -- FIXME: somehow, jj bookmark list -r :: and jj bookmark list return different results.
        _args = vim.list_extend(_args, {
          "-r",
          "("
            .. ((lopts.src_change and lopts.limit_to_change and api.get_change_id(lopts.src_change)) or (lopts.src_change and lopts.limit_to_branch and ("::" .. api.get_change_id(
              lopts.src_change
            ) .. "- | " .. api.get_change_id(lopts.src_change) .. "+::")) or (lopts.src_change and (":: ~" .. api.get_change_id(lopts.src_change))) or "::")
            .. ")"
            .. (excluded_revset ~= "" and (" ~ (" .. excluded_revset .. ")") or ""),
        })
      end
      -- elseif lopts.tags and lopts.limit_to_change then
      --   return fn(vim.tbl_extend("force", largs, {
      --     [lopts.args_key or (lopts.tags and "tags" or "bookmarks")] = vim.tbl_map(function(t)
      --       return {
      --         name = t,
      --         id = largs.src_change and largs.src_change.id,
      --         id_short = largs.src_change and largs.src_change.id_short,
      --         commit_id = largs.src_change and largs.src_change.commit_id,
      --       }
      --     end, largs.src_change and largs.src_change.tags or {}),
      --   }))
    end
    -- the list of bookmarks does not contain an indicator for git bookmarks that aren't tracked on other remotes
    jujutsu.cli(largs.ctx, cmd, {
      args = _args,
      on_exit = vim.schedule_wrap(function(out)
        local bts = {}
        for _, line in ipairs(vim.split(out.stdout, "\n")) do
          local bt = parsers.parse_bookmark_or_tag(line)
          -- exclude bookmarks without a remote - jujutsu lists them, their use hasn't materialized for me, yet
          if bt and bt.present and bt.remote and bt.remote ~= "" then
            if
              (lopts.remote == false and bt.remote ~= "git")
              or (lopts.remote == true and bt.remote == "git")
              or (lopts.tracked == false and bt.tracked)
              or (lopts.tracked == true and not bt.tracked)
            then
              -- noop
            else
              bts = vim.list_extend(bts, { bt })
            end
          else
            -- noop
          end
        end
        if #bts == 0 and not lopts.err_continue then
          if lopts.err_notify or lopts.err_notify == nil then
            vim.notify("No " .. (lopts.tags and "tags" or "bookmarks") .. " found.", vim.log.levels.WARN)
          end
          return
        end
        if #bts == 0 then
          fn(largs)
        else
          fn(vim.tbl_extend("force", largs, {
            [lopts.args_key or (lopts.tags and "tags" or "bookmarks")] = bts,
          }))
        end
      end),
    })
  end
end

--- Retrieve data about the file name that the cursor is on
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts Options
--- - err_notify Send notification is change is not found
--- - err_continue Continue execution callback execution on error
--- @return function
function M.with_file_at_position(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    assert(largs.ctx, "Context not provided: ctx")
    local winid = vim.api.nvim_get_current_win()
    local bufid = vim.api.nvim_win_get_buf(winid)
    if bufid ~= largs.ctx.buf then
      -- somehow the incorrect window/buffer is being edited
      return
    end
    local pos = vim.api.nvim_win_get_cursor(winid)
    local line = vim.fn.getbufoneline(largs.ctx.buf, pos[1])
    local file = parsers.parse_filename(line, pos[1])
    if file == nil and not lopts.err_continue then
      if lopts.err_notify or lopts.err_notify == nil then
        vim.notify("No file name found.", vim.log.levels.WARN)
      end
    else
      return fn(vim.tbl_extend("force", largs, { file = file }))
    end
  end
end

--- Search change at position
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts | {search_downwards?: boolean, linenr_from_file?: boolean, linenr_offset?: number} Options
--- - search_downwards Search downwards, instead of upwards
--- - linenr_from_file Line number the search should start from, if not provided, the cursor position is used
--- - linenr_offset Offset that is added to line numer, e.g. 1 to start search in the next / previous line
--- - parse_change Line parser function (defaults to `parsers.parse_change`)
--- @return function
function M.search_change(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    local parse_line = lopts.parse_change or parsers.parse_change
    assert(largs.ctx, "Context not provided: ctx")
    local winid = vim.api.nvim_get_current_win()
    local bufid = vim.api.nvim_win_get_buf(winid)
    if bufid ~= largs.ctx.buf then
      -- somehow the incorrect window/buffer is being edited
      return
    end
    -- starting point for search, current lnie + offset
    local linenr = (lopts.linenr_from_file and largs.file and largs.file.linenr or vim.api.nvim_win_get_cursor(winid)[1]) + (lopts.linenr_offset or 0)
    local change
    if lopts.search_downwards then
      ---@diagnostic disable-next-line: param-type-mismatch
      for idx, line in ipairs(vim.fn.getbufline(largs.ctx.buf, linenr, "$")) do
        change = parse_line(line, linenr + idx - 1)
        if change then
          break
        end
      end
    else
      while linenr > 0 do
        change = parse_line(vim.fn.getbufoneline(largs.ctx.buf, linenr), linenr)
        if change then
          break
        end
        linenr = linenr - 1
      end
    end
    if change == nil and not lopts.err_continue then
      if lopts.err_notify or lopts.err_notify == nil then
        vim.notify("Change data not found.", vim.log.levels.WARN)
      end
    else
      return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "src_change"] = change }))
    end
  end
end

--- Search diff hunk that position
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts | {search_downwards?: boolean, linenr?: number, linenr_offset?: number, skip_past_change?: boolean, skip_past_file?: boolean} Options
--- - search_downwards Search downwards, instead of upwards
--- - linenr Line number the search should start from, if not provided, the cursor position is used
--- - linenr_offset Offset that is added to line numer, e.g. 1 to start search in the next / previous line
--- - skip_past_change Skip search past the next change
--- - skip_past_file Skip search past the next file
--- @return function
function M.search_hunk(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    assert(largs.ctx, "Context not provided: ctx")
    local winid = vim.api.nvim_get_current_win()
    local bufid = vim.api.nvim_win_get_buf(winid)
    if bufid ~= largs.ctx.buf then
      -- somehow the incorrect window/buffer is being edited
      return
    end
    -- starting point for search, current lnie + offset
    local cursor_line = vim.api.nvim_win_get_cursor(winid)[1]
    local linenr = (lopts.linenr or cursor_line) + (lopts.linenr_offset or 0)
    local hunk
    if lopts.search_downwards then
      ---@diagnostic disable-next-line: param-type-mismatch
      for idx, line in ipairs(vim.fn.getbufline(largs.ctx.buf, linenr, "$")) do
        hunk = parsers.parse_hunk(line, linenr + idx - 1, 0)
        if hunk then
          break
        end
        local file = parsers.parse_filename(line, linenr + idx - 1)
        if file and not lopts.skip_past_file then
          break
        end
        local change = parsers.parse_change(line, linenr + idx - 1)
        if change and not lopts.skip_past_change then
          break
        end
      end
    else
      local uncount_removed_lines = 0
      while linenr > 0 do
        local line = vim.fn.getbufoneline(largs.ctx.buf, linenr)
        if vim.startswith(line, "-") then
          uncount_removed_lines = uncount_removed_lines + 1
        end
        hunk = parsers.parse_hunk(line, linenr, cursor_line - linenr - 1 - uncount_removed_lines)
        if hunk then
          break
        end
        local file = parsers.parse_filename(line, linenr)
        if file and not lopts.skip_past_file then
          break
        end
        local change = parsers.parse_change(line, linenr)
        if change and not lopts.skip_past_change then
          break
        end
        linenr = linenr - 1
      end
    end
    if not hunk and not lopts.err_continue then
      if lopts.err_notify or lopts.err_notify == nil then
        vim.notify("File data not found.", vim.log.levels.WARN)
      end
    else
      return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "hunk"] = hunk }))
    end
  end
end

--- Search filename that position
--- @param fn fun(args?: WithArgs): boolean Callback function
--- and the extracted change information. The function is only called when a filename is found at the cursor position
--- @param opts? WithOpts | {search_downwards?: boolean, linenr?: number, linenr_offset?: number, skip_past_change?: boolean} Options
--- - search_downwards Search downwards, instead of upwards
--- - linenr Line number the search should start from, if not provided, the cursor position is used
--- - linenr_offset Offset that is added to line numer, e.g. 1 to start search in the next / previous line
--- - skip_past_change Skip search past the next change
--- @return function
function M.search_file(fn, opts)
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local lopts = opts or {}
    assert(largs.ctx, "Context not provided: ctx")
    local winid = vim.api.nvim_get_current_win()
    local bufid = vim.api.nvim_win_get_buf(winid)
    if bufid ~= largs.ctx.buf then
      -- somehow the incorrect window/buffer is being edited
      return
    end
    -- starting point for search, current lnie + offset
    local linenr = (lopts.linenr or vim.api.nvim_win_get_cursor(winid)[1]) + (lopts.linenr_offset or 0)
    local file
    if lopts.search_downwards then
      ---@diagnostic disable-next-line: param-type-mismatch
      for idx, line in ipairs(vim.fn.getbufline(largs.ctx.buf, linenr, "$")) do
        file = parsers.parse_filename(line, linenr + idx - 1)
        if file then
          break
        end
        local change = (lopts.parse_change or parsers.parse_change)(line, linenr + idx - 1)
        if change and not lopts.skip_past_change then
          break
        end
      end
    else
      while linenr > 0 do
        local line = vim.fn.getbufoneline(largs.ctx.buf, linenr)
        file = parsers.parse_filename(line, linenr)
        if file then
          break
        end
        local change = (lopts.parse_change or parsers.parse_change)(line, linenr)
        if change and not lopts.skip_past_change then
          break
        end
        linenr = linenr - 1
      end
    end
    if file == nil and not lopts.err_continue then
      if lopts.err_notify or lopts.err_notify == nil then
        vim.notify("File data not found.", vim.log.levels.WARN)
      end
    else
      return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "file"] = file }))
    end
  end
end

--- Detect whether Neovim is currently in visual mode
--- @return boolean
function M.is_visual_mode()
  local mode = vim.api.nvim_get_mode().mode
  return mode == "v" or mode == "V" or mode == "\22"
end

--- Exit visual mode if currently active
function M.stop_visual_mode()
  if M.is_visual_mode() then
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
  end
end

--- Return 1-indexed {start_line, end_line} for the current visual selection (or current line in normal mode)
--- @return number, number
function M.get_visual_range()
  if M.is_visual_mode() then
    local vpos = vim.fn.getpos("v")[2]
    local cpos = vim.fn.getpos(".")[2]
    return math.min(vpos, cpos), math.max(vpos, cpos)
  end
  local cur = vim.api.nvim_win_get_cursor(0)[1]
  return cur, cur
end

--- Return the default register name based on 'clipboard'
--- @return string
local function get_default_register()
  local cb = vim.o.clipboard
  if cb:find("unnamedplus") then
    return "+"
  elseif cb:find("unnamed") then
    return "*"
  end
  return '"'
end

--- Read change/commit IDs from an explicitly supplied register (e.g. `"app`)
--- Returns nil if the default register is active or the register is empty.
--- @param reg? string Register name (defaults to vim.v.register)
--- @return Change[]?
function M.get_register_changes(reg)
  local r = reg or vim.v.register
  if not r or r == "" or r == get_default_register() then
    return nil
  end
  local content = vim.trim(vim.fn.getreg(r) or "")
  if content == "" then
    return nil
  end
  local changes = {}
  for token in content:gmatch("%S+") do
    table.insert(changes, api.construct_dummy_change(token))
  end
  return #changes > 0 and changes or nil
end

--- Centralized visual-mode selection wrapper.
--- In visual mode, extracts all selected changes and files in the visual range,
--- determines whether all selected files belong to a single change, exits visual mode
--- (unless opts.keep_visual is true), and passes visual/changes/files/single_change in args.
--- In normal mode, passes args.visual = false transparently.
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? {keep_visual?: boolean} Options
--- @return fun(args?: WithArgs): boolean
function M.with_visual_selection(fn, opts)
  local lopts = opts or {}
  --- @param args? WithArgs Arguments
  --- @return boolean?
  return function(args)
    local largs = args or {}
    local is_visual = M.is_visual_mode()
    if not is_visual then
      return fn(vim.tbl_extend("force", largs, { visual = false }))
    end
    assert(largs.ctx, "Context not provided: ctx")
    local start_line, end_line = M.get_visual_range()
    -- Find the enclosing change above start_line (for files selected without their header)
    local current_change = nil
    for lnr = start_line, 1, -1 do
      local ch = parsers.parse_change(vim.fn.getbufoneline(largs.ctx.buf, lnr), lnr)
      if ch then
        current_change = ch
        break
      end
    end
    local changes = {}
    local files = {}
    local file_change_ids = {}
    local lines = vim.api.nvim_buf_get_lines(largs.ctx.buf, start_line - 1, end_line, false)
    for idx, line in ipairs(lines) do
      local lnr = start_line + idx - 1
      local ch = parsers.parse_change(line, lnr)
      if ch then
        current_change = ch
        table.insert(changes, ch)
      else
        local f = parsers.parse_filename(line, lnr)
        if f then
          f.change = current_change
          table.insert(files, f)
          if current_change then
            file_change_ids[current_change.id] = current_change
          end
        end
      end
    end
    local single_change = nil
    if #files > 0 then
      local unique_count = 0
      for _, ch in pairs(file_change_ids) do
        unique_count = unique_count + 1
        single_change = ch
      end
      if unique_count ~= 1 then
        single_change = nil
      end
    end
    if not lopts.keep_visual then
      M.stop_visual_mode()
    end
    return fn(vim.tbl_extend("force", largs, {
      visual = true,
      changes = changes,
      files = files,
      single_change = single_change,
      src_change = changes[1] or single_change or largs.src_change,
    }))
  end
end

--- Tests validity of buffer, returns nil if buffer is not valid, otherwise the passed in buffer id
--- @param buf number? Buffer ID
--- @return number?
function M.is_valid(buf)
  if buf and vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_is_loaded(buf) then
    return buf
  end
end

return M
