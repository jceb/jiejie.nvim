local api = require("jiejie.api")
local helpers = require("jiejie.log_buffer_helpers")
local jujutsu = require("jiejie.jujutsu")
local log_diff = require("jiejie.log_diff")
local log_view = require("jiejie.log_view")
local buffer = require("jiejie.buffer")

--- Log buffer mappings
local M = {}

--- @type table<string, fun(opts?: {}): fun()>
M.fns = {
  --

  --- @param opts {bang?: boolean}
  --- - bang: Execute a shell command instead of a vim command
  --- @return fun(args?: WithArgs): boolean
  ["."] = function(opts)
    local lopts = opts or {}
    return helpers.with_visual_selection(function(args)
      local home = vim.api.nvim_replace_termcodes("<Home>" .. (lopts.bang and "<Right>" or ""), true, false, true)
      if args.visual then
        if not args.files or #args.files == 0 then
          vim.notify("No files found in visual selection", vim.log.levels.WARN)
          return false
        end
        local fnames = vim.tbl_map(function(f)
          return "./" .. vim.fn.fnameescape(f.filename)
        end, args.files)
        local cmd = vim.api.nvim_replace_termcodes(":<C-u>" .. (lopts.bang and "!" or "") .. " " .. table.concat(fnames, " "), true, false, true)
        vim.api.nvim_feedkeys(cmd .. home, "n", false)
        return true
      end
      return helpers.search_file(function(fargs)
        vim.api.nvim_feedkeys(":" .. (lopts.bang and "!" or "") .. " ./" .. vim.fn.fnameescape(fargs.file.filename) .. home, "n", false)
        return true
      end)(args)
    end, { keep_visual = true })
  end,

  --- @param opts {key: string, search_downwards?: boolean, to_change?: boolean, to_file?: boolean, to_every_section?: boolean}
  --- - key string Key that is invoking the call - when count is provided, this key is fed into vim for each iteration of count
  --- - search_downwards: Search downwards
  --- - to_change: Jump to next change, ignore other sections
  --- - to_file: Jump to next file, ignore other sections
  --- - to_every_section: Jump to next section
  --- @return fun(args?: WithArgs): boolean
  ["]"] = function(opts)
    local lopts = opts or {}
    local search_change = lopts.search_change or helpers.search_change
    -- search_downwards: could be 1, if no next file is discovered, we could skip past the actual heading
    -- else: could be -1, if no next file is discovered, we could skip past the actual heading
    local linenr_offset = lopts.search_downwards and 1 or -1
    local cmp = function(v1, v2, smaller_than)
      if smaller_than then
        return v1 < v2
      else
        return v1 > v2
      end
    end
    return helpers.search_file(
      search_change(
        helpers.search_file(
          search_change(function(args)
            local count = vim.v.count
            local _winid = vim.api.nvim_get_current_win()
            local cur_linenr = vim.api.nvim_win_get_cursor(_winid)[1]
            local linenr = 1
            local change_linenr = lopts.search_downwards and (args.src_change and args.src_change.linenr) or (args.cur_change and args.cur_change.linenr) or 1
            if (not lopts.to_file and not args.cur_file and not args.file) or lopts.to_change then
              -- Cursor is on a change, jump to next change
              if (not args.cur_file or lopts.to_change) and args.src_change then
                linenr = args.src_change.linenr
              elseif args.cur_change then
                linenr = args.cur_change.linenr
              end
              if (lopts.search_downwards and linenr < cur_linenr) or (not lopts.search_downwards and linenr > cur_linenr) then
                -- mitigate any logic imperfections
                linenr = cur_linenr
              end
            else
              -- Cursor is on a file
              if args.file then
                if cmp(args.file.linenr, change_linenr, lopts.search_downwards) then
                  -- File is within the current change
                  if lopts.to_file or lopts.to_every_section then
                    linenr = args.file.linenr
                  else
                    linenr = not args.cur_file and args.src_change and args.src_change.linenr or args.file.linenr
                  end
                else
                  if lopts.to_every_section then
                    if
                      (lopts.search_downwards and cur_linenr >= change_linenr and change_linenr < args.file.linenr)
                      or (not lopts.search_downwards and cur_linenr <= change_linenr and change_linenr > args.file.linenr)
                    then
                      linenr = args.file.linenr
                    else
                      -- search_downwards: File is in the next change, jump to the next change
                      -- else: File is in the next change, jump to the current change
                      linenr = change_linenr
                    end
                  else
                    if lopts.to_file then
                      linenr = args.file.linenr
                    else
                      linenr = not args.cur_file and args.src_change and args.src_change.linenr or args.file.linenr
                    end
                  end
                end
              else
                if lopts.to_file then
                  linenr = args.cur_file and args.cur_file.linenr or cur_linenr
                else
                  -- search_downwards: File is in the next change, jump to the next change
                  -- else: File is in the next change, jump to the current change
                  linenr = cmp(cur_linenr, change_linenr, lopts.search_downwards) and change_linenr or cur_linenr
                end
              end
            end
            local pos = { linenr, 0 }
            api.set_cursor(_winid, pos)
            if count > 1 then
              vim.fn.feedkeys((count - 1) .. lopts.key)
            end
            return true
          end, {
            search_downwards = lopts.search_downwards,
            linenr_from_file = not lopts.search_downwards,
            linenr_offset = linenr_offset,
            err_continue = true,
          }),
          {
            search_downwards = lopts.search_downwards,
            linenr_offset = linenr_offset,
            skip_past_change = true,
            parse_change = lopts.parse_change,
            err_continue = true,
          }
        ),
        { args_key = "cur_change", err_continue = true }
      ),
      { args_key = "cur_file", parse_change = lopts.parse_change, err_continue = true }
    )
  end,

  --- Jump to next/previous inline diff hunk (`]c` / `[c`)
  --- @param opts? {search_downwards?: boolean}
  --- @return fun(args?: WithArgs): boolean
  ["]c"] = function(opts)
    local lopts = opts or {}
    local offset = lopts.search_downwards and 1 or -1
    return function(args)
      local count = math.max(vim.v.count, 1)
      local winid = vim.api.nvim_get_current_win()
      local jumped = false
      for _ = 1, count do
        local found_hunk = nil
        helpers.search_hunk(function(hargs)
          found_hunk = hargs.hunk
          return true
        end, {
          search_downwards = lopts.search_downwards,
          linenr_offset = offset,
          skip_past_file = true,
          skip_past_change = true,
          err_continue = true,
        })(args)
        if not found_hunk then
          break
        end
        api.set_cursor(winid, { found_hunk.linenr, 0 })
        jumped = true
      end
      return jumped
    end
  end,

  --- @param opts {before?: boolean}
  --- - before: Shift before the current commit
  --- @return fun(args?: WithArgs): boolean
  [">"] = function(opts)
    local lopts = opts or {}
    --- @param args WithArgs
    return helpers.with_visual_selection(function(args)
      local run_shift = function(src_changes, _dst_change)
        local _args = {}
        local src_short_ids = {}
        for _, sc in ipairs(src_changes) do
          table.insert(_args, "-r")
          table.insert(_args, api.get_change_id(sc))
          table.insert(src_short_ids, api.get_change_id(sc, true))
        end
        vim.list_extend(_args, {
          lopts.before and "-B" or "-A",
          api.get_change_id(_dst_change),
        })
        local dst_adjacent_changes = api.get_adjacent_changes(args.ctx, _dst_change, { children = not lopts.before })
        for _, c in ipairs(dst_adjacent_changes) do
          vim.list_extend(_args, {
            lopts.before and "-A" or "-B",
            api.get_change_id(c),
          })
        end
        api.cli(args.ctx, "rebase", {
          args = jujutsu.ignore_immutable(_args, { force = args.force }),
          on_notify = vim.notify,
          on_exit = function()
            local dst_id = api.get_change_id(_dst_change, true)
            vim.notify(
              "Shifted change(s) " .. table.concat(src_short_ids, ", ") .. " " .. (lopts.before and "before" or "after") .. " change " .. dst_id,
              vim.log.levels.INFO
            )
          end,
        })
      end
      if args.visual then
        if not args.changes or #args.changes == 0 then
          vim.notify("No changes found in visual selection", vim.log.levels.WARN)
          return false
        end
        local anchor = lopts.before and args.changes[#args.changes] or args.changes[1]
        local dst_changes = api.get_adjacent_changes(args.ctx, anchor, { children = not lopts.before })
        if #dst_changes > 1 then
          vim.ui.select(dst_changes, {
            prompt = "Select " .. (lopts.before and "parent" or "child") .. " to shift " .. (lopts.before and "before" or "after") .. ": ",
            format_item = function(change)
              return api.get_change_id(change, true) .. (change.description_first_line or "")
            end,
          }, function(change, _)
            if not change then
              return vim.notify("Selection failed", vim.log.levels.WARN)
            end
            run_shift(args.changes, change)
          end)
          return true
        elseif #dst_changes > 0 then
          run_shift(args.changes, dst_changes[1])
          return true
        else
          vim.notify("No " .. (lopts.before and "parent" or "child") .. " found for change " .. api.get_change_id(anchor, true), vim.log.levels.WARN)
          return false
        end
      end
      return helpers.search_change(function(sargs)
        local src_change
        local dst_change
        local action = function(_dst_change)
          if _dst_change.current_working_copy then
            vim.notify(
              "The working copy change " .. api.get_change_id(_dst_change, true) .. " is already in the position you asked to move it to",
              vim.log.levels.WARN
            )
            return
          end
          run_shift({ src_change }, _dst_change)
        end
        if sargs.dst_change.current_working_copy then
          src_change = sargs.dst_change
          local dst_changes = api.get_adjacent_changes(sargs.ctx, sargs.dst_change, { children = not lopts.before })
          if #dst_changes > 1 then
            vim.ui.select(dst_changes, {
              prompt = "Select " .. (lopts.before and "parent" or "child") .. "to swap position with",
              format_item = function(change)
                return api.get_change_id(change, true) .. (change.description_first_line or "")
              end,
            }, function(change, _)
              if not change then
                return vim.notify("Selection failed", vim.log.levels.WARN)
              end
              action(change)
            end)
            return true
          elseif #dst_changes > 0 then
            dst_change = dst_changes[1]
          else
            vim.notify("No " .. (lopts.before and "parent" or "child") .. " found for change " .. api.get_change_id(src_change, true), vim.log.levels.WARN)
            return false
          end
        else
          src_change = api.construct_dummy_change("@")
          dst_change = sargs.dst_change
        end
        action(dst_change)
        return true
      end, { args_key = "dst_change" })(args)
    end)
  end,

  --- @param opts {with_action?: number, remote?: boolean, tracked?: boolean, drop_change?: boolean, limit_to_change?: boolean, limit_to_branch?: boolean} Options
  --- - with_action: 1 (default): create, 2: move, 4: forget, 8: delete, 16: rename, 32: move trunk(), 64: move closest bookmark, 128: track bookark, 256: untrack bookmark
  --- - remote: If set to nil, consider local and remote bookmarks, if set to false, only consider local bookmarks, if set to true, only consider remote bookmarks
  --- - tracked: If set to nil, consider untracked and tracked bookmarks, if set to false, only consider untracked bookmarks, if set to true, only consider tracked bookmarks
  --- - drop_change: Drops change and pass nil instead
  --- - limit_to_change: Limits bookmark / tag search to the current change
  --- - limit_to_branch: Limits bookmark search to the current branch (::@- | @+::) - not applie for tag selection
  --- @return fun(args?: WithArgs): boolean
  cb = function(opts)
    local lopts = opts or {}
    local with_bookmarks = function(fn)
      if lopts.with_action ~= 2 ^ 0 then
        --- @param args WithArgs
        --- @return boolean
        return function(args)
          return helpers.with_bookmarks_or_tags(fn, {
            src_change = not lopts.drop_change and args.src_change or nil,
            remote = lopts.remote,
            tracked = lopts.tracked,
            limit_to_change = lopts.limit_to_change,
            limit_to_branch = lopts.limit_to_branch,
          })(args)
        end
      end
      return fn
    end
    if lopts.with_action == 2 ^ 7 or lopts.with_action == 2 ^ 8 then
      return helpers.search_change(with_bookmarks(helpers.with_bookmark_or_tag(function(_args)
        local action = lopts.with_action == 2 ^ 7 and "track" or "untrack"
        local msg = lopts.with_action == 2 ^ 7 and "Started" or "Stopped"
        local fn_action = function(args)
          local cargs = { action, args.bookmark.name }
          if args.remote then
            table.insert(cargs, "--remote")
            table.insert(cargs, args.remote)
          end
          api.cli(args.ctx, "bookmark", {
            args = cargs,
            on_exit = function()
              vim.notify(
                msg .. " tracking " .. args.bookmark.name .. " on change " .. args.bookmark.id_short .. " and remote " .. args.remote .. "",
                vim.log.levels.INFO
              )
            end,
          })
          return true
        end
        -- if _args.bookmark.remote and _args.bookmark.remote ~= "" and _args.bookmark.remote ~= "git" then
        --   _args.remote = _args.bookmark.remote
        --   fn_action(_args)
        -- else
        return helpers.with_remote(fn_action, { prompt = "Select remote to " .. action .. " boorkmark " .. _args.bookmark.name .. ": " })(_args)
        -- end
        -- return true
      end, {
        prompt = "Select " .. (lopts.remote and "remote" or "local") .. " boorkmark to " .. (lopts.with_action == 2 ^ 7 and "track" or "untrack") .. ":",
      })))
    elseif lopts.with_action == 2 ^ 6 then
      return helpers.search_change(function(args)
        local cargs = { "advance", "-t", api.get_change_id(args.src_change) }
        api.cli(args.ctx, "bookmark", {
          args = cargs,
          on_exit = function()
            vim.notify("Bookmark advanced to change" .. api.get_change_id(args.src_change, true), vim.log.levels.INFO)
          end,
        })
        return true
      end)
    elseif lopts.with_action == 2 ^ 5 then
      return helpers.search_change(function(args)
        api.bookmark_move(args.ctx, args.src_change, "trunk()", { force = args.force, from = true, on_notify = vim.notify })
        return true
      end)
    end
    --- @param args WithArgs
    return helpers.search_change(with_bookmarks(helpers.with_bookmark_or_tag(function(args)
      if lopts.with_action == 2 ^ 4 then
        helpers.with_bookmark_or_tag(function(__args)
          local cargs = { "rename", args.bookmark.name, __args.bookmark.name }
          if __args.force then
            table.insert(cargs, "--overwrite-existing")
          end
          api.cli(args.ctx, "bookmark", {
            args = cargs,
            on_exit = function()
              vim.notify("Bookmark renamed: " .. args.bookmark.name .. " → " .. __args.bookmark.name, vim.log.levels.INFO)
            end,
          })
          return true
        end, { prompt = "Enter new name for bookmark " .. args.bookmark.name .. ": " })({
          ctx = args.ctx,
          args_key = "bookmark",
        })
      elseif lopts.with_action == 2 ^ 3 then
        api.cli(args.ctx, "bookmark", {
          args = { "delete", args.bookmark.name },
          on_exit = function()
            vim.notify("Bookmark deleted: " .. args.bookmark.name, vim.log.levels.INFO)
          end,
        })
      elseif lopts.with_action == 2 ^ 2 then
        api.cli(args.ctx, "bookmark", {
          args = { "forget", args.bookmark.name },
          on_exit = function()
            vim.notify("Bookmark forgotten: " .. args.bookmark.name, vim.log.levels.INFO)
          end,
        })
      elseif lopts.with_action == 2 ^ 1 then
        api.bookmark_move(args.ctx, args.src_change, args.bookmark.name, { force = args.force, on_notify = vim.notify })
      elseif lopts.with_action == 2 ^ 0 then
        api.cli(args.ctx, "bookmark", {
          args = { "create", "-r", api.get_change_id(args.src_change), args.bookmark.name },
          on_exit = function()
            vim.notify("Bookmark created: " .. args.bookmark.name, vim.log.levels.INFO)
          end,
        })
      else
        vim.notify("Unknown action", vim.log.levels.ERROR)
        error("Unknown action")
        return false
      end
      return true
    end)))
  end,

  --- @param opts {with_action?: number, remote?: boolean, tracked?: boolean, drop_change?: boolean, limit_to_change?: boolean, limit_to_branch?: boolean, tags?: boolean}
  --- - with_action: 1 (default): simple merge, 2: pick change id, 4: pick bookmark
  --- - remote: If set to nil, consider local and remote bookmarks, if set to false, only consider local bookmarks, if set to true, only consider remote bookmarks
  --- - tracked: If set to nil, consider untracked and tracked bookmarks, if set to false, only consider untracked bookmarks, if set to true, only consider tracked bookmarks
  --- - drop_change: Drops change and pass nil instead
  --- - limit_to_change: Limits bookmark / tag search to the current change
  --- - limit_to_branch: Limits bookmark search to the current branch (::@- | @+::) - not applie for tag selection
  --- - tags: Apply to tags
  --- @return fun(args?: WithArgs): boolean
  cm = function(opts)
    local lopts = opts or {}
    local with_input = function(fn)
      if lopts.with_action == 2 ^ 2 then
        --- @param args WithArgs
        --- @return boolean
        return function(args)
          return helpers.with_bookmarks_or_tags(helpers.with_bookmark_or_tag(fn), {
            src_change = not lopts.drop_change and args.src_change or nil,
            remote = lopts.remote,
            tracked = lopts.tracked,
            limit_to_change = lopts.limit_to_change,
            limit_to_branch = lopts.limit_to_branch,
            tags = lopts.tags,
          })(args)
        end
      elseif lopts.with_action == 2 ^ 1 then
        return helpers.with_target_change(fn)
      elseif lopts.with_action == 2 ^ 0 then
        return fn
      else
        vim.notify("Unknown action", vim.log.levels.ERROR)
        error("Unknown action")
        return function() end
      end
    end
    --- @param args WithArgs
    return helpers.with_visual_selection(function(vargs)
      if vargs.visual and lopts.with_action == 2 ^ 0 then
        if not vargs.changes or #vargs.changes < 2 then
          vim.notify("Select at least 2 changes to merge", vim.log.levels.WARN)
          return false
        end
        api.change_new(vargs.ctx, {
          force = vargs.force,
          changes = vargs.changes,
          on_exit = function()
            vim.notify("Merged changes " .. vim
              .iter(vargs.changes)
              :map(function(change)
                return api.get_change_id(change, true), nil
              end)
              :join(", "), vim.log.levels.INFO)
          end,
        })
        return true
      end
      return helpers.search_change(with_input(function(args)
        local changes = { api.construct_dummy_change("@") }
        if lopts.with_action == 2 ^ 2 then
          table.insert(changes, api.construct_dummy_change(args.bookmark.name))
        elseif lopts.with_action == 2 ^ 1 then
          if args.dst_changes then
            vim.list_extend(changes, args.dst_changes)
          elseif args.dst_change then
            table.insert(changes, args.dst_change)
          end
        elseif lopts.with_action == 2 ^ 0 then
          if args.src_change.current_working_copy then
            vim.notify("Can't merge @ with itself", vim.log.levels.ERROR)
            return
          end
          table.insert(changes, args.src_change)
        else
          vim.notify("Unknown action", vim.log.levels.ERROR)
          return false, "Unknown action"
        end
        api.change_new(args.ctx, {
          force = args.force,
          changes = changes,
          on_exit = function()
            vim.notify("Merged chagnes " .. vim
              .iter(changes)
              :map(function(change)
                ---@diagnostic disable-next-line: missing-return-value it's correct
                return api.get_change_id(
                  ---@diagnostic disable-next-line: param-type-mismatch it's a change object
                  change,
                  true
                )
              end)
              :join(", "), vim.log.levels.INFO)
          end,
        })
        return true
      end))(vargs)
    end)
  end,

  --- @param opts {with_action?: number, args?: string[]}
  --- - with_action: 1 (default): new branch, 2: change before, 4: change inbetween, 8: user entry
  --- - args: Additional arguments
  --- @return fun(args?: WithArgs): boolean
  cn = function(opts)
    local lopts = opts or {}
    --- @param args WithArgs
    return helpers.search_change(function(args)
      if lopts.with_action == 2 ^ 3 then
        return helpers.with_target_change(function(_args)
          api.change_new(args.ctx, {
            force = _args.force,
            changes = _args.dst_changes and _args.dst_changes or _args.dst_change and { _args.dst_change },
            args = lopts.args,
            on_exit = function()
              vim.notify("Added new change inbetween " .. api.get_change_id(_args.src_change, true) .. " and its children", vim.log.levels.INFO)
            end,
          })
          return true
        end)(args)
      elseif lopts.with_action == 2 ^ 2 then
        api.change_new(args.ctx, {
          force = args.force,
          before = { args.src_change },
          args = lopts.args,
          on_exit = function()
            vim.notify("Added new change inbetween " .. api.get_change_id(args.src_change, true) .. " and its children", vim.log.levels.INFO)
          end,
        })
      elseif lopts.with_action == 2 ^ 1 then
        api.change_new(args.ctx, {
          force = args.force,
          before = api.get_adjacent_changes(args.ctx, args.src_change, { children = true }),
          after = { args.src_change },
          args = lopts.args,
          on_exit = function()
            vim.notify("Added new change before " .. api.get_change_id(args.src_change, true), vim.log.levels.INFO)
          end,
        })
      elseif lopts.with_action == 2 ^ 0 then
        api.change_new(args.ctx, {
          force = args.force,
          changes = { args.src_change },
          args = lopts.args,
          on_exit = function()
            vim.notify("Added new change branch after " .. api.get_change_id(args.src_change, true), vim.log.levels.INFO)
          end,
        })
      else
        vim.notify("Unknown action", vim.log.levels.ERROR)
        error("Unknown action")
        return false
      end
      return true
    end)
  end,

  --- @param opts {tags?: boolean, with_change?: number, remote?: boolean, tracked?: boolean, drop_change?: boolean, limit_to_change?: boolean, limit_to_branch?: boolean, tags?: boolean}
  --- - tags: Use tags instead of bookmarks
  --- - with_change: 1 (default): use change under cursor, 2: prompt for change id, 4: prompt for bookmark
  --- - remote: If set to nil, consider local and remote bookmarks, if set to false, only consider local bookmarks, if set to true, only consider remote bookmarks
  --- - tracked: If set to nil, consider untracked and tracked bookmarks, if set to false, only consider untracked bookmarks, if set to true, only consider tracked bookmarks
  --- - drop_change: Drops change and pass nil instead
  --- - limit_to_change: Limits bookmark / tag search to the current change
  --- - limit_to_branch: Limits bookmark search to the current branch (::@- | @+::) - not applie for tag selection
  --- - tags: Apply to tags
  --- @return fun(args?: WithArgs): boolean
  p = function(opts)
    local lopts = opts or {}
    local use_change = function(fn)
      if lopts.with_change == 2 ^ 1 then
        return helpers.with_target_change(fn)
      elseif lopts.with_change == 2 ^ 2 then
        --- @param args WithArgs
        return helpers.search_change(function(args)
          return helpers.with_bookmarks_or_tags(helpers.with_bookmark_or_tag(fn, { tags = lopts.tags }), {
            src_change = not lopts.drop_change and args.src_change or nil,
            remote = lopts.remote,
            tracked = lopts.tracked,
            limit_to_change = lopts.limit_to_change,
            limit_to_branch = lopts.limit_to_branch,
            tags = lopts.tags,
          })(args)
        end)
      elseif lopts.with_change == 2 ^ 0 then
        return helpers.search_change(fn, { args_key = "dst_change" })
      else
        vim.notify("Unknown action", vim.log.levels.ERROR)
        error("Unknown action")
        return function() end
      end
    end
    --- @param args WithArgs
    return function(raw_args)
      local reg_changes = helpers.get_register_changes()
      return helpers.with_visual_selection(function(vargs)
        local src_changes
        if vargs.visual then
          if not vargs.changes or #vargs.changes == 0 then
            vim.notify("No changes found in visual selection", vim.log.levels.WARN)
            return false
          end
          src_changes = vargs.changes
        elseif reg_changes and #reg_changes > 0 then
          src_changes = reg_changes
        else
          src_changes = { api.construct_dummy_change("@") }
        end

        local execute_duplicate = function(args)
          ---@diagnostic disable-next-line: param-type-mismatch param is defined
          local dst_change = lopts.with_change == 2 ^ 2 and api.construct_dummy_change(lopts.tags and args.tag.name or args.bookmark.name) or args.dst_change
          local cli_args = { "-d", api.get_change_id(dst_change) }
          local src_short_ids = {}
          for _, sc in ipairs(src_changes) do
            table.insert(cli_args, api.get_change_id(sc))
            table.insert(src_short_ids, api.get_change_id(sc, true))
          end
          api.cli(args.ctx, "duplicate", {
            args = jujutsu.ignore_immutable(cli_args, { force = args.force }),
            on_notify = vim.notify,
            on_exit = function()
              vim.notify("Duplicated change(s) " .. table.concat(src_short_ids, ", ") .. " onto " .. api.get_change_id(dst_change, true), vim.log.levels.INFO)
            end,
          })
          return true
        end

        if vargs.visual and lopts.with_change == 2 ^ 0 then
          return execute_duplicate(vim.tbl_extend("force", vargs, { dst_change = api.construct_dummy_change("@") }))
        end
        return use_change(execute_duplicate)(vargs)
      end)(raw_args)
    end
  end,

  --- @param opts {with_action?: number, remote?: boolean, tracked?: boolean, drop_change?: boolean, limit_to_change?: boolean, limit_to_branch?: boolean}
  --- - with_action: 1 (default): create, 2: move, 4: delete, 128: track bookark, 256: untrack bookmark
  --- - remote: If set to nil, consider local and remote bookmarks, if set to false, only consider local bookmarks, if set to true, only consider remote bookmarks
  --- - tracked: If set to nil, consider untracked and tracked bookmarks, if set to false, only consider untracked bookmarks, if set to true, only consider tracked bookmarks
  --- - drop_change: Drops change and pass nil instead
  --- - limit_to_change: Limits bookmark / tag search to the current change
  --- - limit_to_branch: Limits bookmark search to the current branch (::@- | @+::) - not applie for tag selection
  --- @return fun(args?: WithArgs): boolean
  ct = function(opts)
    local lopts = opts or {}
    local with_tags = function(fn)
      if lopts.with_action ~= 2 ^ 0 then
        --- @param args WithArgs
        --- @return boolean
        return function(args)
          return helpers.with_bookmarks_or_tags(fn, {
            src_change = not lopts.drop_change and args.src_change or nil,
            remote = lopts.remote,
            tracked = lopts.tracked,
            limit_to_change = lopts.limit_to_change,
            limit_to_branch = lopts.limit_to_branch, -- not yet supported by jj
            tags = true,
          })(args)
        end
      end
      return fn
    end
    --- @param args WithArgs
    if lopts.with_action == 2 ^ 7 or lopts.with_action == 2 ^ 8 then
      return helpers.search_change(with_tags(helpers.with_bookmark_or_tag(function(_args)
        local action = lopts.with_action == 2 ^ 7 and "track" or "untrack"
        local msg = lopts.with_action == 2 ^ 7 and "Started" or "Stopped"
        local fn_action = function(args)
          local cargs = { action, args.tag.name }
          if args.remote then
            table.insert(cargs, "--remote")
            table.insert(cargs, args.remote)
          end
          api.cli(args.ctx, "tag", {
            args = cargs,
            on_exit = function()
              vim.notify(msg .. " tracking " .. args.tag.name .. " on change " .. args.tag.id_short .. " and remote " .. args.remote .. "", vim.log.levels.INFO)
            end,
          })
          return true
        end
        -- if _args.tag.remote and _args.tag.remote ~= "" and _args.tag.remote ~= "git" then
        --   _args.remote = _args.tag.remote
        --   fn_action(_args)
        -- else
        return helpers.with_remote(fn_action, { prompt = "Select remote to " .. action .. " tag " .. _args.tag.name .. ": " })(_args)
        -- end
        -- return true
      end, {
        tags = true,
        prompt = "Select "
          .. (lopts.remote and "remote" or "local")
          .. " "
          .. (lopts.tags and "tag" or "boorkmark")
          .. " to "
          .. (lopts.with_action == 2 ^ 7 and "track" or "untrack")
          .. ":",
      })))
    else
      return helpers.search_change(with_tags(helpers.with_bookmark_or_tag(function(args)
        if lopts.with_action == 2 ^ 2 then
          api.cli(args.ctx, "tag", {
            args = { "delete", args.tag.name },
            on_exit = function()
              vim.notify("Tag deleted: " .. args.tag.name, vim.log.levels.INFO)
            end,
          })
        elseif lopts.with_action == 2 ^ 1 then
          api.cli(args.ctx, "tag", {
            args = { "set", "-r", api.get_change_id(args.src_change), "--allow-move", args.tag.name },
            on_exit = function()
              vim.notify("Tag " .. args.tag.name .. " moved to change " .. api.get_change_id(args.src_change), vim.log.levels.INFO)
            end,
          })
        elseif lopts.with_action == 2 ^ 0 then
          api.cli(args.ctx, "tag", {
            args = { "set", "-r", api.get_change_id(args.src_change), args.tag.name },
            on_exit = function()
              vim.notify("Tag created: " .. args.tag.name, vim.log.levels.INFO)
            end,
          })
        else
          vim.notify("Unknown action", vim.log.levels.ERROR)
          error("Unknown action")
          return false
        end
        return true
      end, { tags = true })))
    end
  end,

  --- @param opts {negate?: boolean}
  --- - negate: Negate count
  --- @return fun(args?: WithArgs): boolean
  ctrl_a = function(opts)
    local lopts = opts or {}
    --- @param args WithArgs
    return helpers.with_count(function(args)
      api.log_revisions_adjust(args.ctx, { adjustment = args.count })
      return true
    end, { negate = lopts.negate })
  end,

  --- @param opts {split_direction?: SplitDirection, diff_commit_under_cursor?: boolean}
  --- - split_direction: Split direction
  --- - diff_commit_under_cursor: Diff commit under against its parents instead of diffing against @
  --- @return fun(args?: WithArgs): boolean
  d = function(opts)
    --- @param args WithArgs
    return helpers.search_file(helpers.search_change(function(args)
      local lopts = opts or {}
      --- @type RepositoryPath[]
      local files = {}
      if args.src_change.current_working_copy or lopts.diff_commit_under_cursor then
        table.insert(files, { path = args.file.filename, change = args.src_change })
        local ancestors = api.get_adjacent_changes(args.ctx, args.src_change)
        for _, change in ipairs(ancestors) do
          table.insert(files, { path = args.file.filename, change = change })
        end
      else
        --- @type Change
        ---@diagnostic disable-next-line: missing-fields
        local working_copy_change = api.construct_dummy_change("@")
        table.insert(files, { path = args.file.filename, change = working_copy_change })
        table.insert(files, { path = args.file.filename, change = args.src_change })
      end
      api.diff_split(args.ctx, files, { split_direction = lopts.split_direction, previous_win = true, open_first_file = true })
      return true
    end))
  end,

  --- @param opts {split_direction?: SplitDirection}
  --- - split_direction: Split direction
  --- @return fun(args?: WithArgs): boolean
  o = function(opts)
    --- @param args WithArgs
    return helpers.search_file(helpers.search_change(function(args)
      local lopts = opts or {}
      log_diff.diff_close(args.ctx)
      api.object_edit(args.ctx, args.file.filename, args.src_change, { edit_cmd = api.SPLIT_DIRECTION_FN[lopts.split_direction] })
      return true
    end))
  end,

  --- @param opts {limit_to_change?: boolean, remote?: boolean}
  --- - limit_to_change?: boolean
  --- - remote: If set to nil, consider local and remote bookmarks, if set to false, only consider local bookmarks, if set to true, only consider remote bookmarks
  --- @return fun(args?: WithArgs): boolean
  gr = function(opts)
    local lopts = opts or {}
    --- @param ___args WithArgs
    return helpers.search_change(function(___args)
      return helpers.with_bookmarks_or_tags(function(__args)
        return helpers.with_bookmark_or_tag(function(_args)
          return helpers.with_remote(function(args)
            api.cli(args.ctx, "git", {
              args = { "push", "--remote", args.remote, "--bookmark", args.bookmark.name },
              on_exit = function()
                vim.notify("Bookmark " .. args.bookmark.name .. " pushed to remote " .. args.remote, vim.log.levels.INFO)
              end,
            })
            return true
          end, {
            prompt = "Select remote to push bookmark " .. _args.bookmark.name .. " to: ",
          })(_args)
        end)(__args)
      end, {
        src_change = ___args.src_change,
        limit_to_change = lopts.limit_to_change,
        remote = lopts.remote,
        prompt = "Select bookmark to be pushed to a specific remote",
      })(___args)
    end)
  end,

  --- @param opts {close_current_window?: boolean}
  --- - close_current_window: Close the current window in addition to the preview window
  --- @return fun(args?: WithArgs): boolean
  q = function(opts)
    local lopts = opts or {}
    return helpers.with_count(function(_)
      for _, _winid in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.wo[_winid].previewwindow then
          local bufid = vim.api.nvim_win_get_buf(_winid)
          -- close preview window if it has filetype jiejie_change
          if vim.bo[bufid].filetype == "jiejie_change" then
            vim.api.nvim_win_close(_winid, true)
          end
        end
      end
      if lopts.close_current_window then
        vim.api.nvim_win_close(0, true)
      end
      return true
    end)
  end,

  --- @param opts {rebase?: number, with_change?: number, remote?: boolean, tracked?: boolean, drop_change?: boolean, limit_to_change?: boolean, limit_to_branch?: boolean, tags?: boolean}
  --- - tags: List tags instead of bookmarks
  --- - rebase: 1 (default): revision, 2: with descendants, 4: branch
  --- - with_change: 1 (default): use change under cursor, 2: prompt for change id, 4: prompt for bookmark or tag, 8: use trunk()
  --- - remote: If set to nil, consider local and remote bookmarks, if set to false, only consider local bookmarks, if set to true, only consider remote bookmarks
  --- - tracked: If set to nil, consider untracked and tracked bookmarks, if set to false, only consider untracked bookmarks, if set to true, only consider tracked bookmarks
  --- - drop_change: Drops change and pass nil instead
  --- - limit_to_change: Limits bookmark / tag search to the current change
  --- - limit_to_branch: Limits bookmark search to the current branch (::@- | @+::) - not applie for tag selection
  --- @return fun(args?: WithArgs): boolean
  r = function(opts)
    local lopts = opts or {}
    local use_change = function(fn)
      if lopts.with_change == 2 ^ 1 then
        return helpers.with_target_change(fn)
      elseif lopts.with_change == 2 ^ 2 then
        --- @param args WithArgs
        return helpers.search_change(function(args)
          return helpers.with_bookmarks_or_tags(helpers.with_bookmark_or_tag(fn, { tags = lopts.tags }), {
            src_change = not lopts.drop_change and args.src_change or nil,
            remote = lopts.remote,
            tracked = lopts.tracked,
            limit_to_change = lopts.limit_to_change,
            limit_to_branch = lopts.limit_to_branch,
            tags = lopts.tags,
          })(args)
        end)
      elseif lopts.with_change == 2 ^ 3 then
        return function(args)
          return fn(vim.tbl_extend("force", args, { dst_change = api.construct_dummy_change("trunk()") }))
        end
      elseif lopts.with_change == 2 ^ 0 then
        return helpers.search_change(fn, { args_key = "dst_change" })
      else
        vim.notify("Unknown action", vim.log.levels.ERROR)
        error("Unknown action")
        return function() end
      end
    end
    return helpers.with_visual_selection(function(vargs)
      local src_changes
      if vargs.visual then
        if not vargs.changes or #vargs.changes == 0 then
          vim.notify("No changes found in visual selection", vim.log.levels.WARN)
          return false
        end
        src_changes = vargs.changes
      else
        src_changes = { api.construct_dummy_change("@") }
      end
      local execute_rebase = function(args)
        ---@diagnostic disable-next-line: param-type-mismatch tag or bookmark are always set
        local dst_change = lopts.with_change == 2 ^ 2 and api.construct_dummy_change(lopts.tags and args.tag.name or args.bookmark.name) or args.dst_change
        if lopts.with_change == 2 ^ 2 then
          dst_change.immutable = false
        end
        local flag = lopts.rebase == 2 ^ 2 and "-b" or lopts.rebase == 2 ^ 1 and "-s" or "-r"
        local cli_args = {}
        local src_short_ids = {}
        for _, sc in ipairs(src_changes) do
          table.insert(cli_args, flag)
          table.insert(cli_args, api.get_change_id(sc))
          table.insert(src_short_ids, api.get_change_id(sc, true))
        end
        vim.list_extend(cli_args, { "-d", api.get_change_id(dst_change) })
        api.cli(args.ctx, "rebase", {
          args = jujutsu.ignore_immutable(cli_args, { force = args.force }),
          on_notify = vim.notify,
          on_exit = function()
            vim.notify("Rebased change(s) " .. table.concat(src_short_ids, ", ") .. " onto " .. api.get_change_id(dst_change, true), vim.log.levels.INFO)
          end,
        })
        return true
      end
      if vargs.visual and lopts.with_change == 2 ^ 0 then
        return execute_rebase(vim.tbl_extend("force", vargs, { dst_change = api.construct_dummy_change("@") }))
      end
      return use_change(execute_rebase)(vargs)
    end)
  end,

  --- @type fun(args?: WithArgs): boolean Callback function
  ctrl_c = function(args)
    local stopped = require("jiejie.context").stop_jobs(args.ctx.root)
    if #stopped > 0 then
      vim.notify("Stopped: " .. table.concat(stopped, ", "), vim.log.levels.WARN)
    else
      vim.notify("No running jj command to stop", vim.log.levels.INFO)
    end
    return true
  end,

  --- @type fun(args?: WithArgs): boolean Callback function
  R = function(args)
    local _winid = vim.api.nvim_get_current_win()
    local pos = vim.api.nvim_win_get_cursor(_winid)
    api.reload(args.ctx, function()
      vim.notify("Log reloaded", vim.log.levels.INFO)
      api.set_cursor(_winid, pos)
    end, { on_notify = vim.notify })
    return true
  end,

  --- @param opts? WithOpts | {with_action?: number, args?: string[], tags?: boolean, remote?: boolean, tracked?: boolean}
  --- - with_action: 1 (default): switch, 2: close dynamic view, 4: view bookmark / tag, 8: file view, 16: manually enter revset, 32: description, 64: author, 128: manual input author
  --- - tags Handle tags instead of bookmarks
  --- - args: Additional arguments
  --- - remote: If set to nil, consider local and remote bookmarks, if set to false, only consider local bookmarks, if set to true, only consider remote bookmarks
  --- - tracked: If set to nil, consider untracked and tracked bookmarks, if set to false, only consider untracked bookmarks, if set to true, only consider tracked bookmarks
  --- @return fun(args?: WithArgs): boolean
  s = function(opts)
    local lopts = opts or {}
    --- @param fn fun(args: WithArgs): boolean
    local with_view = function(fn)
      --- @param _args WithArgs
      --- @return boolean
      return function(_args)
        local largs = _args or {}
        --- @type LogView?
        local view
        local current_view = log_view.get_log_view_current(_args.ctx.buf)
        if not current_view then
          error("Unable to determine current view")
        end
        if lopts.with_action == 2 ^ 7 then
          vim.ui.input({ prompt = "Enter author: " }, function(author)
            if not author or author == "" then
              return
            end
            local author_escaped = vim.fn.escape(author, '"')
            view = {
              id = "author-" .. author,
              revset = current_view.revset .. ' & (author(glob:"*' .. author_escaped .. '*") | committer(glob:"*' .. author_escaped .. '*"))',
              description = author,
            }
            log_view.add_dynamic_view(view)
            fn(vim.tbl_extend("force", largs, { [lopts.args_key or "view"] = view }))
          end)
          return true
        elseif lopts.with_action == 2 ^ 6 then
          local email = vim.trim(largs.src_change.email)
          local email_escaped = vim.fn.escape(email, '"')
          view = {
            id = email,
            revset = current_view.revset .. ' & (author_email("' .. email_escaped .. '") | committer_email("' .. email_escaped .. '"))',
            description = email,
          }
          log_view.add_dynamic_view(view)
        elseif lopts.with_action == 2 ^ 5 then
          vim.ui.input({ prompt = "Enter description: " }, function(description)
            if not description or description == "" then
              return
            end
            local description_escaped = vim.fn.escape(description, '"')
            view = {
              id = "desc-" .. description,
              revset = current_view.revset .. ' & description(glob:"*' .. description_escaped .. '*")',
              description = description,
            }
            log_view.add_dynamic_view(view)
            fn(vim.tbl_extend("force", largs, { [lopts.args_key or "view"] = view }))
          end)
          return true
        elseif lopts.with_action == 2 ^ 4 then
          vim.ui.input({ prompt = "Enter revset: " }, function(revset)
            if not revset or revset == "" then
              return
            end
            view = {
              id = revset,
              revset = revset,
              description = revset,
            }
            log_view.add_dynamic_view(view)
            fn(vim.tbl_extend("force", largs, { [lopts.args_key or "view"] = view }))
          end)
          return true
        elseif lopts.with_action == 2 ^ 3 then
          return helpers.with_visual_selection(function(vargs)
            if vargs.visual then
              if vargs.files and #vargs.files > 0 then
                local paths = vim.tbl_map(function(f)
                  return f.filename
                end, vargs.files)
                local basenames = vim.tbl_map(function(p)
                  return vim.fs.basename(p)
                end, paths)
                view = {
                  id = table.concat(paths, "_"),
                  revset = current_view and (current_view.revset or "::") or "::",
                  paths = paths,
                  description = table.concat(basenames, ","),
                }
                log_view.add_dynamic_view(view)
                return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "view"] = view }))
              elseif vargs.changes and #vargs.changes > 0 then
                local parts = vim.tbl_map(function(c)
                  return "::" .. api.get_change_id(c)
                end, vargs.changes)
                local short_parts = vim.tbl_map(function(c)
                  return "::" .. c.id_short
                end, vargs.changes)
                view = {
                  id = table.concat(parts, "|"),
                  revset = table.concat(parts, " | "),
                  description = table.concat(short_parts, "|"),
                }
                log_view.add_dynamic_view(view)
                return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "view"] = view }))
              end
              vim.notify("No changes or files found in visual selection", vim.log.levels.WARN)
              return false
            end
            return helpers.search_change(helpers.search_file(function(args)
              local revset = (args.file and current_view and (current_view.revset or "::")) or ("::" .. api.get_change_id(args.src_change))
              local description = (args.file and vim.fs.basename(args.file.filename)) or ("::" .. args.src_change.id_short)
              view = {
                id = args.file and args.file.filename or args.src_change.id,
                revset = revset,
                paths = args.file and { args.file.filename },
                description = description,
              }
              log_view.add_dynamic_view(view)
              return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "view"] = view }))
            end, { err_continue = true }))(vargs)
          end)(_args)
        elseif lopts.with_action == 2 ^ 2 then
          return helpers.with_bookmarks_or_tags(
            --- @param args WithArgs
            helpers.with_bookmark_or_tag(function(args)
              local bm_revset = "::" .. (lopts.tags and args.tag.name or args.bookmark.name)
              local revset = bm_revset .. " | " .. (lopts.tags and args.tag.name or args.bookmark.name) .. (lopts.args and lopts.args or "")
              view = {
                id = revset,
                revset = revset,
                description = bm_revset,
              }
              log_view.add_dynamic_view(view)
              return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "view"] = view }))
            end, { tags = lopts.tags }),
            { tags = lopts.tags, remote = lopts.remote, tracked = lopts.tracked }
          )(_args)
        elseif lopts.with_action == 2 ^ 1 then
          if vim.v.count > 0 then
            current_view = log_view.get_log_view(_args.ctx.buf, vim.v.count)
          end
          if not current_view or not current_view.id or not log_view.remove_dynamic_view(current_view) then
            vim.notify("View isn't a dynamic and can't be removed", vim.log.levels.WARN)
            return false
          end
          if vim.v.count > 0 then
            view = log_view.get_log_view_current(_args.ctx.buf)
          end
          if not view then
            view = log_view.get_log_view_previous(_args.ctx.buf)
          end
          if not view then
            view = log_view.get_log_view(_args.ctx.buf, 1)
          end
          if not view then
            vim.notify("Previous view does not exist", vim.log.levels.WARN)
            return false
          end
        elseif lopts.with_action == 2 ^ 0 then
          local view_nr
          if vim.v.count > 0 then
            view_nr = vim.v.count
            view = log_view.get_log_view(_args.ctx.buf, view_nr)
            if not view then
              vim.notify("View " .. view_nr .. " does not exist", vim.log.levels.WARN)
              return false
            end
          else
            -- switch to previous view
            view = log_view.get_log_view_previous(_args.ctx.buf)
            if not view then
              vim.notify("Previous view does not exist, yet", vim.log.levels.WARN)
              return false
            end
          end
        else
          vim.notify("Unknown action", vim.log.levels.ERROR)
          error("Unknown action")
          return false
        end
        if view then
          return fn(vim.tbl_extend("force", largs, { [lopts.args_key or "view"] = view }))
        end
        return false
      end
    end
    return with_view(
      --- @param args WithArgs
      --- @return boolean
      function(args)
        if args.view then
          log_view.set_log_view(args.ctx.buf, args.view)
          local log_dirty_check = require("jiejie.log_dirty_check")
          log_dirty_check.dirty_mark_content(args.ctx.buf)
          log_dirty_check.do_dirty_check()
        end
        return true
      end
    )
  end,

  --- @param opts? {vertical?: boolean, log?: JiejieBufferType}
  --- - vertical: Split vertically
  --- @return fun(args?: WithArgs): boolean
  so = function(opts)
    --- @param args WithArgs
    --- @return boolean
    return function(args)
      local lopts = opts or {}
      api.show_log(args.ctx, { vertical = lopts.vertical, buffer_type = lopts.log, change = args.src_change })
      return true
    end
  end,

  --- @param opts {commit_id?: boolean, message_or_filename?: boolean}
  --- - commit_id: Copy commit id or else the change id if not message_or_filename
  --- - message_or_filename: Copy commit message or file name
  --- @return fun(args?: WithArgs): boolean
  y = function(opts)
    local lopts = opts or {}
    local locate = function(fn)
      if lopts.message_or_filename then
        return helpers.with_file_at_position(helpers.with_change_at_position(fn, { err_continue = true }), { err_continue = true })
      else
        return helpers.search_change(fn)
      end
    end
    return function(raw_args)
      local reg = vim.v.register
      return helpers.with_visual_selection(function(vargs)
        if vargs.visual then
          local copy
          local copied = ""
          if lopts.message_or_filename then
            if vargs.files and #vargs.files > 0 then
              copy = table.concat(
                vim.tbl_map(function(f)
                  return f.filename
                end, vargs.files),
                " "
              )
              copied = "filename(s)"
            elseif vargs.changes and #vargs.changes > 0 then
              copy = table.concat(
                vim.tbl_map(function(c)
                  return c.description_first_line or ""
                end, vargs.changes),
                "\n"
              )
              copied = "description(s)"
            end
          elseif vargs.changes and #vargs.changes > 0 then
            if lopts.commit_id then
              copy = table.concat(
                vim.tbl_map(function(c)
                  return c.commit_id
                end, vargs.changes),
                " "
              )
              copied = "commit id(s)"
            else
              copy = table.concat(
                vim.tbl_map(function(c)
                  return api.get_change_id(c, true)
                end, vargs.changes),
                " "
              )
              copied = "change id(s)"
            end
          end
          if copy and copy ~= "" then
            vim.fn.setreg(reg, copy)
            vim.notify("Yanked " .. copied .. " " .. copy .. (reg ~= '"' and ' into "' .. reg or ""), vim.log.levels.INFO)
          else
            vim.notify("Nothing to yank in visual selection", vim.log.levels.WARN)
          end
          return true
        end
        return locate(function(args)
          local copy
          local copied = ""
          if lopts.message_or_filename then
            if args.file then
              copy = args.file.filename
              copied = "filename"
            elseif args.src_change then
              copy = args.src_change.description_first_line
              copied = "description"
            end
          else
            if lopts.commit_id then
              copy = args.src_change.commit_id
              copied = "commit id"
            else
              copy = api.get_change_id(args.src_change, true)
              copied = "change id"
            end
          end
          if copy then
            vim.fn.setreg(reg, copy)
            vim.notify("Yanked " .. copied .. " " .. copy .. (reg ~= '"' and ' into "' .. reg or ""), vim.log.levels.INFO)
          else
            vim.fn.feedkeys(vim.v.count1 .. '"' .. reg .. "yy", "n")
          end
          return true
        end)(vargs)
      end)(raw_args)
    end
  end,

  --
}

--- @type table<number, {key: string|string[], fn: fun(args?: WithArgs), desc: string, with_force?: boolean, with_allow_backwards?: boolean, visual?: boolean}>
M.nmaps = {
  --

  -- Navigation maps {{{1
  {
    key = "<CR>",
    fn = helpers.with_change_at_position(
      helpers.search_hunk(
        helpers.search_file(
          helpers.search_change(function(args)
            if args.pos_change then
              api.change_edit(args.ctx, args.pos_change, { force = args.force, on_notify = vim.notify })
            elseif args.file then
              log_diff.diff_close(args.ctx)
              api.object_edit(args.ctx, args.file.filename, args.src_change, { previous_win = true, hunk = args.hunk })
            else
              vim.schedule(function()
                vim.notify("No file or change found under the curor", vim.log.levels.WARN)
              end)
            end
            return true
          end),
          { err_continue = true }
        ),
        { err_continue = true }
      ),
      { err_continue = true, args_key = "pos_change" }
    ),
    with_force = true,
    desc = "Edit change or file",
  },
  {
    key = "o",
    fn = M.fns.o({ split_direction = api.SPLIT_DIRECTION.horizontal }),
    desc = "Open in split",
  },
  {
    key = "gO",
    fn = M.fns.o({ split_direction = api.SPLIT_DIRECTION.vertical }),
    desc = "Open in vertical split",
  },
  {
    key = "O",
    fn = M.fns.o({ split_direction = api.SPLIT_DIRECTION.tab }),
    desc = "Open in tab",
  },
  {
    key = "<Tab>",
    fn = helpers.search_file(
      helpers.search_change(
        helpers.search_hunk(
          helpers.search_file(
            helpers.search_change(function(args)
              local count = vim.v.count
              local _winid = vim.api.nvim_get_current_win()
              local linenr
              if args.cur_file and args.cur_change then
                if not log_diff.diff_shown(args.cur_file, args.cur_change, args.ctx) then
                  log_diff.diff_show(args.ctx, args.cur_file, args.cur_change)
                  linenr = args.cur_file.linenr + 1
                elseif args.hunk and args.hunk.linenr > args.cur_file.linenr then
                  if args.file and args.hunk.linenr < args.file.linenr then
                    if args.src_change and args.hunk.linenr < args.src_change.linenr then
                      linenr = args.hunk.linenr
                    end
                  end
                end
              end
              if not linenr then
                linenr = math.min(args.file and args.file.linenr or math.huge, args.src_change and args.src_change.linenr or math.huge)
              end
              local pos = { linenr, 0 }
              if pos[1] ~= math.huge then
                api.set_cursor(_winid, pos)
                if count > 1 then
                  vim.fn.feedkeys((count - 1) .. "i")
                end
              end
              return true
            end, { search_downwards = true, err_continue = true, linenr_offset = 1 }),
            { search_downwards = true, err_continue = true, linenr_offset = 1, skip_past_change = true }
          ),
          { search_downwards = true, err_continue = true, linenr_offset = 1 }
        ),
        { args_key = "cur_change", err_continue = true }
      ),
      { args_key = "cur_file", err_continue = true }
    ),
    desc = "Next file or hunk",
  },
  {
    key = "K",
    fn = helpers.search_change(function(args)
      args.src_change.current_working_copy = false -- force the revision to be displayed
      api.object_edit(args.ctx, nil, args.src_change, { edit_cmd = vim.cmd.pedit })
      return true
    end),
    desc = "Preview change",
  },
  {
    key = "(",
    fn = M.fns["]"]({ key = "(", search_downwards = false, to_every_section = true }),
    desc = "Prev change or file",
  },
  {
    key = ")",
    fn = M.fns["]"]({ key = ")", search_downwards = true, to_every_section = true }),
    desc = "Next change or file",
  },
  {
    key = "{",
    fn = M.fns["]"]({ key = "{", search_downwards = false, to_change = true }),
    desc = "Prev change",
  },
  {
    key = "}",
    fn = M.fns["]"]({ key = "}", search_downwards = true, to_change = true }),
    desc = "Next change",
  },
  {
    key = "[[",
    fn = M.fns["]"]({ key = "[[", search_downwards = false }),
    desc = "Prev section",
  },
  {
    key = "]]",
    fn = M.fns["]"]({ key = "]]", search_downwards = true }),
    desc = "Next section",
  },
  {
    key = "[m",
    fn = M.fns["]"]({ key = "[m", search_downwards = false, to_file = true }),
    desc = "Prev file",
  },
  {
    key = "]m",
    fn = M.fns["]"]({ key = "]m", search_downwards = true, to_file = true }),
    desc = "Next file",
  },
  {
    key = "[c",
    fn = M.fns["]c"]({ search_downwards = false }),
    desc = "Prev hunk",
  },
  {
    key = "]c",
    fn = M.fns["]c"]({ search_downwards = true }),
    desc = "Next hunk",
  },

  -- Diff maps {{{1
  {
    key = "d?",
    fn = function()
      api.show_help("d")
    end,
    desc = "Diff help",
  },
  {
    key = "=",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if vargs.files and #vargs.files > 0 then
          local first_change = vargs.files[1].change
          if first_change then
            api.toggle_diff(vargs.ctx, first_change, { files = vargs.files, on_notify = vim.notify })
          end
          return true
        elseif vargs.changes and #vargs.changes > 0 then
          api.toggle_diff(vargs.ctx, vargs.changes, { on_notify = vim.notify })
          return true
        end
        vim.notify("No changes or files found in visual selection", vim.log.levels.WARN)
        return false
      end
      return helpers.search_file(
        helpers.search_change(function(args)
          api.toggle_diff(args.ctx, args.src_change, { file = args.file, on_notify = vim.notify })
          return true
        end),
        { err_continue = true }
      )(vargs)
    end),
    visual = true,
    desc = "Toggle inline diff",
  },
  {
    key = "g=",
    fn = function(args)
      api.close_all_diffs(args.ctx)
    end,
    desc = "Close all inline diffs",
  },
  {
    key = "dD",
    fn = M.fns.d({ diff_commit_under_cursor = true }),
    desc = "Diff file vs ancestors",
  },
  {
    key = "dd",
    fn = M.fns.d(),
    desc = "Diff file vs @",
  },
  {
    key = "dV",
    fn = M.fns.d({ diff_commit_under_cursor = true, split_direction = api.SPLIT_DIRECTION.vertical }),
    desc = "Vertical diff vs ancestors",
  },
  {
    key = "dv",
    fn = M.fns.d({ split_direction = api.SPLIT_DIRECTION.vertical }),
    desc = "Vertical diff vs @",
  },
  {
    key = "dH",
    fn = M.fns.d({ diff_commit_under_cursor = true, split_direction = api.SPLIT_DIRECTION.horizontal }),
    desc = "Horizontal diff vs ancestors",
  },
  {
    key = "dh",
    fn = M.fns.d({ split_direction = api.SPLIT_DIRECTION.horizontal }),
    desc = "Horizontal diff vs @",
  },
  {
    key = "dS",
    fn = M.fns.d({ diff_commit_under_cursor = true, split_direction = api.SPLIT_DIRECTION.horizontal }),
    desc = "Horizontal diff vs ancestors",
  },
  {
    key = "ds",
    fn = M.fns.d({ split_direction = api.SPLIT_DIRECTION.horizontal }),
    desc = "Horizontal diff vs @",
  },
  {
    key = "dq",
    fn = function(args)
      log_diff.diff_close(args.ctx)
    end,
    desc = "Close diff",
  },
  {
    key = "dr",
    fn = helpers.search_file(helpers.search_change(function(args)
      require("jiejie.conflicts").resolve(args.ctx, args.file.filename, {
        change = args.src_change,
        external = args.force,
      })
      return true
    end)),
    with_force = true,
    desc = "Resolve conflict (3-way merge)",
  },
  {
    key = "dR",
    fn = helpers.search_file(
      helpers.search_change(function(args)
        require("jiejie.conflicts").list_conflicts(args.ctx, {
          revision = args.src_change and api.get_change_id(args.src_change) or nil,
          file = args.file and args.file.filename or nil,
          jump = not args.force,
        })
        return true
      end, { err_continue = true }),
      { err_continue = true }
    ),
    with_force = true,
    desc = "List conflicts in quickfix",
  },

  -- Commit maps {{{1
  {
    key = "c?",
    fn = function()
      api.show_help("c")
    end,
    desc = "Commit help",
  },
  {
    key = "c<space>",
    fn = function()
      vim.fn.feedkeys(":Jj commit ", "n")
    end,
    desc = "Cmd: :Jj commit",
  },
  {
    key = "cA",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if vargs.files and #vargs.files > 0 then
          if not vargs.single_change then
            vim.notify("Visual absorb requires selected files from a single commit", vim.log.levels.WARN)
            return false
          end
          local filenames = vim.tbl_map(function(f)
            return f.filename
          end, vargs.files)
          return helpers.with_target_change(function(targs)
            local dst_changes = targs.dst_changes or (targs.dst_change and { targs.dst_change }) or nil
            api.change_absorb(targs.ctx, vargs.single_change, {
              on_notify = vim.notify,
              dst_changes = dst_changes,
              files = filenames,
              force = targs.force,
            })
            return true
          end, { err_notify = false, default_target = "mutable()" })(vargs)
        elseif vargs.changes and #vargs.changes > 0 then
          api.change_absorb(vargs.ctx, api.construct_dummy_change("@"), {
            on_notify = vim.notify,
            dst_changes = vargs.changes,
            force = vargs.force,
          })
          return true
        end
        vim.notify("No changes or files found in visual selection", vim.log.levels.WARN)
        return false
      end
      return helpers.search_file(
        helpers.search_change(helpers.with_target_change(function(args)
          local dst_changes = args.dst_changes or (args.dst_change and { args.dst_change }) or nil
          api.change_absorb(args.ctx, args.src_change, {
            on_notify = vim.notify,
            dst_changes = dst_changes,
            files = { args.file and args.file.filename or nil },
            force = args.force,
          })
          return true
        end, { err_notify = false, default_target = "mutable()" })),
        { err_notify = false, err_continue = true }
      )(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Absorb into selected change(s)",
  },
  {
    key = "ca",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.files or #vargs.files == 0 or not vargs.single_change then
          vim.notify("Visual absorb requires selected files from a single commit", vim.log.levels.WARN)
          return false
        end
        local filenames = vim.tbl_map(function(f)
          return f.filename
        end, vargs.files)
        api.change_absorb(vargs.ctx, vargs.single_change, {
          on_notify = vim.notify,
          files = filenames,
          force = vargs.force,
        })
        return true
      end
      return helpers.search_file(
        helpers.search_change(function(args)
          api.change_absorb(args.ctx, args.src_change, {
            on_notify = vim.notify,
            files = { args.file and args.file.filename or nil },
            force = args.force,
          })
          return true
        end),
        { err_notify = false, err_continue = true }
      )(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Absorb change or file",
  },
  {
    key = "cba",
    fn = M.fns.cb({ with_action = 2 ^ 6 }),
    desc = "Advance closest bookmark",
  },
  {
    key = { "cbb", "cbc" },
    fn = M.fns.cb({ with_action = 2 ^ 0 }),
    desc = "Create bookmark",
  },
  {
    key = "cbF",
    fn = M.fns.cb({ with_action = 2 ^ 2, drop_change = true, remote = false }),
    desc = "Forget any bookmark",
  },
  {
    key = "cbf",
    fn = M.fns.cb({ with_action = 2 ^ 2, limit_to_change = true, remote = false }),
    desc = "Forget bookmark here",
  },
  {
    key = "cbK",
    fn = M.fns.cb({ with_action = 2 ^ 7, remote = true, tracked = false, drop_change = true }),
    desc = "Track remote bookmark",
  },
  {
    key = "cbk",
    -- FIXME: it's currently very tricky to find out whether a local bookmark isn't tracked remotely, therefore limit
    -- the functionaly to prompt the user to track the local bookmark on a remote
    fn = M.fns.cb({ with_action = 2 ^ 7, remote = false, limit_to_change = true }),
    desc = "Track local bookmark here remotely",
  },
  {
    key = "cbM",
    fn = M.fns.cb({ with_action = 2 ^ 1, remote = false }),
    with_force = true,
    desc = "Move any bookmark here",
  },
  {
    key = "cbm",
    fn = M.fns.cb({ with_action = 2 ^ 1, limit_to_branch = true, remote = false }),
    with_force = true,
    desc = "Move branch bookmark here",
  },
  {
    key = "cbR",
    fn = M.fns.cb({ with_action = 2 ^ 4, drop_change = true, remote = false }),
    desc = "Rename any bookmark",
    with_force = true,
  },
  {
    key = "cbr",
    fn = M.fns.cb({ with_action = 2 ^ 4, limit_to_change = true, remote = false }),
    desc = "Rename bookmark here",
    with_force = true,
  },
  {
    key = "cbt",
    fn = M.fns.cb({ with_action = 2 ^ 5 }),
    desc = "Move trunk() here",
  },
  {
    key = "cbu",
    fn = M.fns.cb({ with_action = 2 ^ 8, remote = true, tracked = true, drop_change = true }),
    desc = "Untrack remote bookmark",
  },
  {
    key = "cbX",
    fn = M.fns.cb({ with_action = 2 ^ 3, drop_change = true, remote = false }),
    desc = "Delete any bookmark",
  },
  {
    key = "cbx",
    fn = M.fns.cb({ with_action = 2 ^ 3, limit_to_change = true, remote = false }),
    desc = "Delete bookmark here",
  },
  {
    key = "cc",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.files or #vargs.files == 0 or not vargs.single_change or not vargs.single_change.current_working_copy then
          vim.notify("Visual commit requires selected files from the currently edited change (@)", vim.log.levels.ERROR)
          return false
        end
        local filenames = vim.tbl_map(function(f)
          return f.filename
        end, vargs.files)
        api.change_commit(vargs.ctx, { files = filenames, on_notify = vim.notify })
        return true
      end
      return helpers.search_file(
        helpers.search_change(function(args)
          if not args.src_change.current_working_copy then
            vim.notify("Commit not possible, curser is not on the currently edited change", vim.log.levels.ERROR)
            return false
          end
          api.change_commit(args.ctx, { files = { args.file and args.file.filename or nil }, on_notify = vim.notify })
          return true
        end),
        { err_continue = true }
      )(vargs)
    end),
    visual = true,
    desc = "Commit change or file",
  },
  {
    key = "pB",
    fn = M.fns.p({ with_change = 2 ^ 2, remote = false }),
    visual = true,
    desc = "Duplicate @ onto any bookmark",
  },
  {
    key = "pb",
    fn = M.fns.p({ with_change = 2 ^ 2, limit_to_branch = true, remote = false }),
    visual = true,
    desc = "Duplicate @ onto branch bookmark",
  },
  {
    key = "pP",
    fn = M.fns.p({ with_change = 2 ^ 1 }),
    visual = true,
    desc = "Duplicate @ onto any change",
  },
  {
    key = "pp",
    fn = M.fns.p({ with_change = 2 ^ 0 }),
    visual = true,
    desc = "Duplicate @ onto change",
  },
  {
    key = { "pt", "pT" },
    fn = M.fns.p({ with_change = 2 ^ 2, tags = true }),
    visual = true,
    desc = "Duplicate @ onto any tag",
  },
  {
    key = "cE",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.changes or #vargs.changes == 0 then
          vim.notify("No changes found in visual selection", vim.log.levels.WARN)
          return false
        end
        api.change_metaedit(vargs.ctx, vargs.changes, { force = vargs.force, on_notify = vim.notify })
        return true
      end
      return helpers.search_change(function(args)
        api.change_metaedit(args.ctx, args.src_change, { force = args.force, on_notify = vim.notify })
        return true
      end)(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Update author and timestamp (metaedit)",
  },
  {
    key = "ce",
    fn = helpers.search_change(function(args)
      api.change_describe(args.ctx, args.src_change, { force = args.force, on_notify = vim.notify })
      return true
    end),
    with_force = true,
    desc = "Edit description",
  },
  {
    key = "cd",
    fn = helpers.search_change(function(args)
      api.change_describe(args.ctx, args.src_change, { firstline = true, force = args.force, on_notify = vim.notify })
      return true
    end),
    with_force = true,
    desc = "Edit description first line",
  },
  {
    key = "yC",
    fn = M.fns.y({ commit_id = true }),
    visual = true,
    desc = "Copy commit ID",
  },
  {
    key = "yc",
    fn = M.fns.y({ commit_id = false }),
    visual = true,
    desc = "Copy change ID",
  },
  {
    key = "yy",
    fn = M.fns.y({ message_or_filename = true }),
    visual = true,
    desc = "Copy message or filename",
  },
  {
    key = "A",
    fn = M.fns.cn({ with_action = 2 ^ 1, args = { "--no-edit" } }),
    with_force = true,
    desc = "Append change (no-edit)",
  },
  {
    key = "a",
    fn = M.fns.cn({ with_action = 2 ^ 1 }),
    with_force = true,
    desc = "Append change",
  },
  {
    key = "I",
    fn = M.fns.cn({ with_action = 2 ^ 2, args = { "--no-edit" } }),
    with_force = true,
    desc = "Insert change before (no-edit)",
  },
  {
    key = "i",
    fn = M.fns.cn({ with_action = 2 ^ 2 }),
    with_force = true,
    desc = "Insert change before",
  },
  {
    key = "cI",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.files or #vargs.files == 0 or not vargs.single_change then
          vim.notify("Visual interactive squash requires selected files from a single commit", vim.log.levels.WARN)
          return false
        end
        local filenames = vim.tbl_map(function(f)
          return f.filename
        end, vargs.files)
        return helpers.with_target_change(function(targs)
          api.change_squash(targs.ctx, vargs.single_change, {
            on_notify = vim.notify,
            dst_change = targs.dst_change,
            files = filenames,
            interactive = true,
            force = targs.force,
          })
          return true
        end, { err_notify = false })(vargs)
      end
      return helpers.search_file(
        helpers.search_change(helpers.with_target_change(function(args)
          api.change_squash(args.ctx, args.src_change, {
            on_notify = vim.notify,
            dst_change = args.dst_change,
            files = { args.file and args.file.filename or nil },
            interactive = true,
            force = args.force,
          })
          return true
        end, { err_notify = false })),
        { err_notify = false, err_continue = true }
      )(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Split into any change",
  },
  {
    key = "ci",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.files or #vargs.files == 0 or not vargs.single_change then
          vim.notify("Visual interactive squash requires selected files from a single commit", vim.log.levels.WARN)
          return false
        end
        local filenames = vim.tbl_map(function(f)
          return f.filename
        end, vargs.files)
        local src_change = vargs.single_change
        local ancestors = api.get_adjacent_changes(vargs.ctx, src_change)
        local action = function(_dst_change)
          api.change_squash(vargs.ctx, src_change, {
            on_notify = vim.notify,
            files = filenames,
            dst_change = _dst_change,
            interactive = true,
            force = vargs.force,
          })
        end
        if #ancestors > 1 then
          vim.ui.select(ancestors, {
            prompt = "Select ancestor",
            format_item = function(change)
              return api.get_change_id(change, true) .. (change.description_first_line or "")
            end,
          }, function(change, _)
            if not change then
              return vim.notify("Selection failed", vim.log.levels.WARN)
            end
            action(change)
          end)
        elseif #ancestors > 0 then
          action(ancestors[1])
        else
          vim.notify("No ancestors found", vim.log.levels.ERROR)
        end
        return true
      end
      return helpers.search_file(
        helpers.search_change(function(args)
          local src_change, dst_change
          if not args.src_change.current_working_copy then
            src_change = api.construct_dummy_change("@")
            dst_change = args.src_change
          else
            src_change = args.src_change
          end
          local action = function(_dst_change)
            api.change_squash(
              args.ctx,
              ---@diagnostic disable-next-line: param-type-mismatch src_change is always set
              src_change,
              {
                on_notify = vim.notify,
                files = { args.file and args.file.filename or nil },
                dst_change = _dst_change,
                interactive = true,
                force = args.force,
              }
            )
          end
          if not dst_change then
            local ancestors = api.get_adjacent_changes(args.ctx, args.src_change)
            if #ancestors > 1 then
              vim.ui.select(ancestors, {
                prompt = "Select ancestor",
                format_item = function(change)
                  return api.get_change_id(change, true) .. (change.description_first_line or "")
                end,
              }, function(change, _)
                if not change then
                  return vim.notify("Selection failed", vim.log.levels.WARN)
                end
                action(change)
              end)
            elseif #ancestors > 0 then
              action(ancestors[1])
            else
              vim.notify("No ancestors found", vim.log.levels.ERROR)
            end
          else
            action(dst_change)
          end
          return true
        end),
        { err_notify = true, err_continue = true }
      )(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Split into parent or change interactively",
  },
  {
    key = "gS",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.files or #vargs.files == 0 or not vargs.single_change then
          vim.notify("Visual split requires selected files from a single commit", vim.log.levels.WARN)
          return false
        end
        local filenames = vim.tbl_map(function(f)
          return f.filename
        end, vargs.files)
        return helpers.with_target_change(function(targs)
          api.change_split(targs.ctx, vargs.single_change, {
            on_notify = vim.notify,
            dst_change = targs.dst_change,
            files = filenames,
            parallel = false,
            force = targs.force,
          })
          return true
        end, { err_notify = false })(vargs)
      end
      return helpers.search_file(
        helpers.search_change(helpers.with_target_change(function(args)
          api.change_split(args.ctx, args.src_change, {
            on_notify = vim.notify,
            dst_change = args.dst_change,
            files = { args.file and args.file.filename or nil },
            parallel = false,
            force = args.force,
          })
          return true
        end, { err_notify = false })),
        { err_notify = false, err_continue = true }
      )(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Split onto any change interactively",
  },
  {
    key = "S",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.files or #vargs.files == 0 or not vargs.single_change then
          vim.notify("Visual split requires selected files from a single commit", vim.log.levels.WARN)
          return false
        end
        local filenames = vim.tbl_map(function(f)
          return f.filename
        end, vargs.files)
        local src_change = vargs.single_change
        local ancestors = api.get_adjacent_changes(vargs.ctx, src_change)
        local action = function(_dst_change)
          api.change_split(vargs.ctx, src_change, {
            on_notify = vim.notify,
            files = filenames,
            dst_change = _dst_change,
            force = vargs.force,
          })
        end
        if #ancestors > 1 then
          vim.ui.select(ancestors, {
            prompt = "Select ancestor",
            format_item = function(change)
              return api.get_change_id(change, true) .. (change.description_first_line or "")
            end,
          }, function(change, _)
            if not change then
              return vim.notify("Selection failed", vim.log.levels.WARN)
            end
            action(change)
          end)
        elseif #ancestors > 0 then
          action(ancestors[1])
        else
          vim.notify("No ancestors found", vim.log.levels.ERROR)
        end
        return true
      end
      return helpers.search_file(
        helpers.search_change(function(args)
          local src_change, dst_change
          if not args.src_change.current_working_copy then
            src_change = api.construct_dummy_change("@")
            dst_change = args.src_change
          else
            src_change = args.src_change
          end
          local action = function(_dst_change)
            api.change_split(
              args.ctx,
              ---@diagnostic disable-next-line: param-type-mismatch src_change is always set
              src_change,
              {
                on_notify = vim.notify,
                files = { args.file and args.file.filename or nil },
                dst_change = _dst_change,
                force = args.force,
              }
            )
          end
          if not dst_change then
            local ancestors = api.get_adjacent_changes(args.ctx, args.src_change)
            if #ancestors > 1 then
              vim.ui.select(ancestors, {
                prompt = "Select ancestor",
                format_item = function(change)
                  return api.get_change_id(change, true) .. (change.description_first_line or "")
                end,
              }, function(change, _)
                if not change then
                  return vim.notify("Selection failed", vim.log.levels.WARN)
                end
                action(change)
              end)
            elseif #ancestors > 0 then
              action(ancestors[1])
            else
              vim.notify("No ancestors found", vim.log.levels.ERROR)
            end
          else
            action(dst_change)
          end
          return true
        end),
        { err_notify = true, err_continue = true }
      )(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Split onto change interactively",
  },
  {
    key = { "cM", "crR" },
    fn = M.fns.cm({ with_action = 2 ^ 1 }),
    with_force = true,
    desc = "Merge @ with any change",
  },
  {
    key = { "cm", "crr" },
    fn = M.fns.cm({ with_action = 2 ^ 0 }),
    with_force = true,
    visual = true,
    desc = "Merge @ with change",
  },
  {
    key = { "crM", "crB" },
    fn = M.fns.cm({ with_action = 2 ^ 2, remote = false }),
    with_force = true,
    desc = "Merge @ with any bookmark",
  },
  {
    key = "cN",
    fn = M.fns.cn({ with_action = 2 ^ 3 }),
    desc = "New branch after any change",
  },
  {
    key = "cn",
    fn = M.fns.cn({ with_action = 2 ^ 0 }),
    desc = "New branch after change",
  },
  {
    key = "s<space>",
    fn = helpers.search_change(function(args)
      vim.fn.feedkeys(":Jj squash -f " .. api.get_change_id(args.src_change, true) .. " ", "n")
      return true
    end),
    desc = "Cmd: :Jj squash",
  },
  {
    key = "cR",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.changes or #vargs.changes == 0 then
          vim.notify("No changes found in visual selection", vim.log.levels.WARN)
          return false
        end
        api.change_revert(vargs.ctx, vargs.changes, { on_notify = vim.notify })
        return true
      end
      return helpers.search_change(function(args)
        api.change_revert(args.ctx, args.src_change, { on_notify = vim.notify })
        return true
      end)(vargs)
    end),
    visual = true,
    desc = "Revert change",
  },
  {
    key = "cS",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.files or #vargs.files == 0 or not vargs.single_change then
          vim.notify("Visual squash requires selected files from a single commit", vim.log.levels.WARN)
          return false
        end
        local filenames = vim.tbl_map(function(f)
          return f.filename
        end, vargs.files)
        return helpers.with_target_change(function(targs)
          api.change_squash(targs.ctx, vargs.single_change, {
            on_notify = vim.notify,
            dst_change = targs.dst_change,
            files = filenames,
            force = targs.force,
          })
          return true
        end, { err_notify = false })(vargs)
      end
      return helpers.search_file(
        helpers.search_change(helpers.with_target_change(function(args)
          api.change_squash(args.ctx, args.src_change, {
            on_notify = vim.notify,
            dst_change = args.dst_change,
            files = { args.file and args.file.filename or nil },
            force = args.force,
          })
          return true
        end, { err_notify = false })),
        { err_notify = false, err_continue = true }
      )(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Squash into any change",
  },
  {
    key = "cs",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.files or #vargs.files == 0 or not vargs.single_change then
          vim.notify("Visual squash requires selected files from a single commit", vim.log.levels.WARN)
          return false
        end
        local filenames = vim.tbl_map(function(f)
          return f.filename
        end, vargs.files)
        local src_change = vargs.single_change
        local ancestors = api.get_adjacent_changes(vargs.ctx, src_change)
        local action = function(_dst_change)
          api.change_squash(vargs.ctx, src_change, {
            on_notify = vim.notify,
            files = filenames,
            dst_change = _dst_change,
            force = vargs.force,
          })
        end
        if #ancestors > 1 then
          vim.ui.select(ancestors, {
            prompt = "Select ancestor",
            format_item = function(change)
              return api.get_change_id(change, true) .. (change.description_first_line or "")
            end,
          }, function(change, _)
            if not change then
              return vim.notify("Selection failed", vim.log.levels.WARN)
            end
            action(change)
          end)
        elseif #ancestors > 0 then
          action(ancestors[1])
        else
          vim.notify("No ancestors found", vim.log.levels.ERROR)
        end
        return true
      end
      return helpers.search_file(
        helpers.search_change(function(args)
          local src_change, dst_change
          if not args.src_change.current_working_copy then
            src_change = api.construct_dummy_change("@")
            dst_change = args.src_change
          else
            src_change = args.src_change
          end
          local action = function(_dst_change)
            api.change_squash(
              args.ctx,
              ---@diagnostic disable-next-line: param-type-mismatch src_change is always set
              src_change,
              {
                on_notify = vim.notify,
                files = { args.file and args.file.filename or nil },
                dst_change = _dst_change,
                force = args.force,
              }
            )
          end
          if not dst_change then
            local ancestors = api.get_adjacent_changes(args.ctx, args.src_change)
            if #ancestors > 1 then
              vim.ui.select(ancestors, {
                prompt = "Select ancestor",
                format_item = function(change)
                  return api.get_change_id(change, true) .. (change.description_first_line or "")
                end,
              }, function(change, _)
                if not change then
                  return vim.notify("Selection failed", vim.log.levels.WARN)
                end
                action(change)
              end)
            elseif #ancestors > 0 then
              action(ancestors[1])
            else
              vim.notify("No ancestors found", vim.log.levels.ERROR)
            end
          else
            action(dst_change)
          end
          return true
        end),
        { err_notify = true, err_continue = true }
      )(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Squash into parent or change",
  },
  {
    key = { "ctt", "ctc" },
    fn = M.fns.ct({ with_action = 2 ^ 0 }),
    desc = "Create tag",
  },
  {
    key = "ctK",
    fn = M.fns.ct({ with_action = 2 ^ 7, remote = true, tracked = false, drop_change = true }),
    desc = "Track remote tag",
  },
  {
    key = "ctk",
    -- FIXME: it's currently very tricky to find out whether a local tag isn't tracked remotely, therefore limit
    -- the functionaly to prompt the user to track the local tag on a remote
    fn = M.fns.ct({ with_action = 2 ^ 7, remote = false, limit_to_change = true }),
    desc = "Track local tag here remotely",
  },
  {
    key = "ctm",
    fn = M.fns.ct({ with_action = 2 ^ 1 }),
    desc = "Move any tag here",
  },
  {
    key = "ctu",
    fn = M.fns.ct({ with_action = 2 ^ 8, remote = true, tracked = true, drop_change = true }),
    desc = "Untrack remote tag",
  },
  {
    key = "ctX",
    fn = M.fns.ct({ with_action = 2 ^ 2 }),
    desc = "Delete any tag",
  },
  {
    key = "ctx",
    fn = M.fns.ct({ with_action = 2 ^ 2, limit_to_change = true }),
    desc = "Delete tag here",
  },
  {
    key = "u",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = function(args)
      api.cli(args.ctx, "undo", { on_notify = vim.notify })
      return true
    end,
    desc = "Undo operation",
  },
  {
    key = "<C-r>",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = function(args)
      api.cli(args.ctx, "redo", { on_notify = vim.notify })
      return true
    end,
    desc = "Redo operation",
  },
  {
    key = "X",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if vargs.changes and #vargs.changes > 0 then
          if #vargs.changes > 1 then
            local short_ids = vim.tbl_map(function(c)
              return api.get_change_id(c, true)
            end, vargs.changes)
            if vim.fn.confirm("Abandon " .. #vargs.changes .. " changes (" .. table.concat(short_ids, ", ") .. ")?", "&Yes\n&No", 2) ~= 1 then
              return false
            end
          end
          api.change_abandon(vargs.ctx, vargs.changes, { force = vargs.force, on_notify = vim.notify })
          return true
        elseif vargs.files and #vargs.files > 0 then
          if not vargs.single_change then
            vim.notify("Selected files must belong to a single commit", vim.log.levels.WARN)
            return false
          end
          local ancestors = api.get_adjacent_changes(vargs.ctx, vargs.single_change)
          local action = function(change)
            api.file_restore(vargs.ctx, vargs.files, change, { force = vargs.force, on_notify = vim.notify })
          end
          if #ancestors > 1 then
            vim.ui.select(ancestors, {
              prompt = "Select ancestor",
              format_item = function(change)
                return api.get_change_id(change, true) .. (change.description_first_line or "")
              end,
            }, function(change, _)
              if not change then
                return vim.notify("Selection failed", vim.log.levels.WARN)
              end
              action(change)
            end)
          elseif #ancestors > 0 then
            action(ancestors[1])
          else
            vim.notify("No ancestors found", vim.log.levels.ERROR)
          end
          return true
        end
        vim.notify("No file or change found in visual selection", vim.log.levels.WARN)
        return false
      end
      return helpers.with_change_at_position(
        helpers.search_file(
          helpers.search_change(function(args)
            if args.pos_change then
              api.change_abandon(args.ctx, args.pos_change, { force = args.force, on_notify = vim.notify })
            elseif args.file then
              local ancestors = api.get_adjacent_changes(args.ctx, args.src_change)
              local action = function(change)
                api.file_restore(args.ctx, args.file, change, { force = args.force, on_notify = vim.notify })
              end
              if #ancestors > 1 then
                vim.ui.select(ancestors, {
                  prompt = "Select ancestor",
                  format_item = function(change)
                    return api.get_change_id(change, true) .. (change.description_first_line or "")
                  end,
                }, function(change, _)
                  if not change then
                    return vim.notify("Selection failed", vim.log.levels.WARN)
                  end
                  action(change)
                end)
              elseif #ancestors > 0 then
                action(ancestors[1])
              else
                vim.notify("No ancestors found", vim.log.levels.ERROR)
              end
            else
              vim.schedule(function()
                vim.notify("No file or change found under the cursor", vim.log.levels.WARN)
              end)
            end
            return true
          end),
          { err_continue = true }
        ),
        { err_continue = true, args_key = "pos_change" }
      )(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Abandon change or restore file",
  },
  {
    key = "x",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.files or #vargs.files == 0 or not vargs.single_change or not vargs.single_change.current_working_copy then
          vim.notify("Visual untrack/track requires selected files from the currently edited change (@)", vim.log.levels.ERROR)
          return false
        end
        local cli_args = { vargs.force and "track" or "untrack" }
        local names = {}
        for _, f in ipairs(vargs.files) do
          table.insert(cli_args, f.filename)
          table.insert(names, f.filename)
        end
        api.cli(vargs.ctx, "file", {
          args = cli_args,
          on_exit = function()
            vim.notify((vargs.force and "Tracking" or "Untracked") .. " file(s) " .. table.concat(names, ", "), vim.log.levels.INFO)
          end,
        })
        return true
      end
      return helpers.search_file(helpers.search_change(function(args)
        if not args.src_change.current_working_copy then
          vim.notify("Untrack only works on the currently edited change", vim.log.levels.ERROR)
          return false
        end
        api.cli(args.ctx, "file", {
          args = {
            args.force and "track" or "untrack",
            args.file.filename,
          },
          on_exit = function()
            vim.notify((args.force and "Tracking" or "Untracked") .. " file " .. args.file.filename, vim.log.levels.INFO)
          end,
        })
        return true
      end))(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Untrack file (! to track)",
  },

  -- Rebase maps {{{1
  {
    key = "r?",
    fn = function()
      api.show_help("r")
    end,
    desc = "Rebase help",
  },
  {
    key = "r<space>",
    fn = helpers.search_change(function(args)
      vim.fn.feedkeys(":Jj rebase -s " .. api.get_change_id(args.src_change, true) .. " ", "n")
      return true
    end),
    desc = "Cmd: :Jj rebase",
  },
  {
    key = "<<",
    fn = M.fns[">"](),
    with_force = true,
    visual = true,
    desc = "Shift @ after change",
  },
  {
    key = ">>",
    fn = M.fns[">"]({ before = true }),
    with_force = true,
    visual = true,
    desc = "Shift @ before change",
  },
  {
    key = { "rbb", "rbB" },
    fn = M.fns.r({ rebase = 2 ^ 2, with_change = 2 ^ 2, remote = false }),
    with_force = true,
    visual = true,
    desc = "Rebase @+branch onto any bookmark",
  },
  {
    key = "rbS",
    fn = M.fns.r({ rebase = 2 ^ 1, with_change = 2 ^ 2 }),
    with_force = true,
    visual = true,
    desc = "Rebase @+descendants onto any bookmark",
  },
  {
    key = "rbs",
    fn = M.fns.r({ rebase = 2 ^ 1, with_change = 2 ^ 2, limit_to_branch = true }),
    with_force = true,
    visual = true,
    desc = "Rebase @+descendants onto branch bookmark",
  },
  {
    key = "rbO",
    fn = M.fns.r({ rebase = 2 ^ 0, with_change = 2 ^ 2, remote = false }),
    with_force = true,
    visual = true,
    desc = "Rebase @ onto any bookmark",
  },
  {
    key = "rbo",
    fn = M.fns.r({ rebase = 2 ^ 0, with_change = 2 ^ 2, limit_to_branch = true, remote = false }),
    with_force = true,
    visual = true,
    desc = "Rebase @ onto branch bookmark",
  },
  {
    key = "rtb",
    fn = M.fns.r({ rebase = 2 ^ 2, with_change = 2 ^ 3 }),
    with_force = true,
    visual = true,
    desc = "Rebase @+branch onto trunk()",
  },
  {
    key = "rts",
    fn = M.fns.r({ rebase = 2 ^ 1, with_change = 2 ^ 3 }),
    with_force = true,
    visual = true,
    desc = "Rebase @+descendants onto trunk()",
  },
  {
    key = "rto",
    fn = M.fns.r({ rebase = 2 ^ 0, with_change = 2 ^ 3 }),
    with_force = true,
    visual = true,
    desc = "Rebase @ onto trunk()",
  },
  {
    key = "rS",
    fn = M.fns.r({ rebase = 2 ^ 1, with_change = 2 ^ 1 }),
    with_force = true,
    visual = true,
    desc = "Rebase @+descendants onto any change",
  },
  {
    key = "rs",
    fn = M.fns.r({ rebase = 2 ^ 1, with_change = 2 ^ 0 }),
    with_force = true,
    visual = true,
    desc = "Rebase @+descendants onto change",
  },
  {
    key = "rO",
    fn = M.fns.r({ rebase = 2 ^ 0, with_change = 2 ^ 1 }),
    with_force = true,
    visual = true,
    desc = "Rebase @ onto any change",
  },
  {
    key = "ro",
    fn = M.fns.r({ rebase = 2 ^ 0, with_change = 2 ^ 0 }),
    with_force = true,
    visual = true,
    desc = "Rebase @ onto change",
  },
  {
    key = "rR",
    fn = M.fns.r({ rebase = 2 ^ 2, with_change = 2 ^ 1 }),
    with_force = true,
    visual = true,
    desc = "Rebase @+branch onto any change",
  },
  {
    key = "rr",
    fn = M.fns.r({ rebase = 2 ^ 2, with_change = 2 ^ 0 }),
    with_force = true,
    visual = true,
    desc = "Rebase @+branch onto change",
  },
  {
    key = "rTb",
    fn = M.fns.r({ rebase = 2 ^ 2, with_change = 2 ^ 2, tags = true }),
    with_force = true,
    visual = true,
    desc = "Rebase @+branch onto any tag",
  },
  {
    key = "rTo",
    fn = M.fns.r({ rebase = 2 ^ 0, with_change = 2 ^ 2, tags = true }),
    with_force = true,
    visual = true,
    desc = "Rebase @ onto any tag",
  },
  {
    key = "rTs",
    fn = M.fns.r({ rebase = 2 ^ 2, with_change = 2 ^ 1, tags = true }),
    with_force = true,
    visual = true,
    desc = "Rebase @+descendants onto any tag",
  },

  -- Workspace maps {{{1
  {
    key = "gwa",
    fn = helpers.search_change(function(args)
      api.workspace_list(args.ctx, function(workspaces)
        local current_root = vim.fn.fnamemodify(args.ctx.root, ":p"):gsub("/$", "")
        local other_count = 0
        for _, ws in ipairs(workspaces) do
          local ws_root = ws.root and vim.fn.fnamemodify(ws.root, ":p"):gsub("/$", "") or nil
          if ws_root ~= current_root then
            other_count = other_count + 1
          end
        end
        local suggested_name = vim.fs.basename(current_root) .. "-" .. (other_count + 1)
        local default_path = vim.fs.joinpath(vim.fs.dirname(current_root), suggested_name)
        vim.ui.input({
          prompt = "New workspace path (after change: " .. api.get_change_id(args.src_change, true) .. "): ",
          default = default_path,
          completion = "dir",
        }, function(input)
          if not input or vim.trim(input) == "" then
            return
          end
          api.workspace_add(args.ctx, args.src_change, input, { on_notify = vim.notify })
        end)
      end)
      return true
    end),
    desc = "Add workspace",
  },
  {
    key = "gwF",
    fn = helpers.with_workspace(function(args)
      api.workspace_forget(args.ctx, args.workspace, { on_notify = vim.notify })
      return true
    end, { prompt = "Select workspace to forget: " }),
    desc = "Forget workspace",
  },
  {
    key = "gwX",
    fn = helpers.with_workspace(function(args)
      api.workspace_remove(args.ctx, args.workspace, { on_notify = vim.notify })
      return true
    end, { prompt = "Select workspace to remove: " }),
    desc = "Remove workspace",
  },
  {
    key = "gwR",
    fn = function(args)
      vim.ui.input({ prompt = "Rename current workspace: " }, function(new_name)
        if not new_name or vim.trim(new_name) == "" then
          return
        end
        api.workspace_rename(args.ctx, new_name, { on_notify = vim.notify })
      end)
    end,
    desc = "Rename current workspace",
  },
  {
    key = { "gws", "gww" },
    fn = helpers.with_workspace(function(args)
      api.workspace_switch(args.ctx, args.workspace, { on_notify = vim.notify })
      return true
    end, { prompt = "Switch to workspace: " }),
    desc = "Switch workspace",
  },

  -- Git maps {{{1
  -- { -- INFO: command currently not supported
  --   key = "gA",
  --   --- @type fun(args?: WithArgs): boolean Callback function
  --   fn = function(args)
  --     api.cli(args.ctx, "git", {
  --       args = { "push", "--all", "--deleted", "--all-remotes" },
  --     })
  --     return true
  --   end,
  --   desc = "Git push everything to all remotes",
  -- },
  {
    key = "gu",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = function(args)
      api.cli(args.ctx, "git", {
        args = { "fetch", "--all-remotes" },
      })
      return true
    end,
    desc = "Git fetch all remotes",
  },
  {
    key = "gP",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = helpers.with_remote(function(args)
      api.cli(args.ctx, "git", {
        args = { "push", "--tracked", "--deleted", "--remote", args.remote },
      })
      return true
    end),
    desc = "Git push to remote",
  },
  {
    key = "gp",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = function(args)
      api.cli(args.ctx, "git", {
        args = { "push", "--tracked", "--deleted" },
      })
      return true
    end,
    desc = "Git push",
  },
  {
    key = "gsA",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = helpers.with_remote(function(args)
      api.cli(args.ctx, "git", {
        args = { "push", "--all", "--deleted", "--remote", args.remote },
        on_exit = function()
          vim.notify("All bookmarks pushed to remote " .. args.remote, vim.log.levels.INFO)
        end,
      })
      return true
    end),
    desc = "Git push all bookmarks to remote",
  },
  {
    key = "gsa",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = function(args)
      api.cli(args.ctx, "git", {
        args = { "push", "--all", "--deleted" },
        on_exit = function()
          vim.notify("All bookmarks pushed", vim.log.levels.INFO)
        end,
      })
      return true
    end,
    desc = "Git push all bookmarks",
  },
  {
    key = { "gsM", "gsB" },
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = M.fns.gr({ remote = false }),
    desc = "Git push any bookmark to remote",
  },
  {
    key = { "gsm", "gsb" },
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = M.fns.gr({ limit_to_change = true, remote = false }),
    desc = "Git push bookmark here to remote",
  },
  {
    key = "gsT",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = helpers.with_remote(function(args)
      local remote = args.remote or "origin"
      api.exec(args.ctx, "git", {
        args = { "push", "--tags", remote },
        on_exit = function()
          vim.notify("Tags pushed " .. "to remote " .. remote, vim.log.levels.INFO)
        end,
      })
      return true
    end),
    desc = "Git push tags to remote",
  },
  {
    key = "gst",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = function(args)
      api.exec(args.ctx, "git", {
        args = { "push", "--tags" },
        on_exit = function()
          vim.notify("Tags pushed", vim.log.levels.INFO)
        end,
      })
      return true
    end,
    desc = "Git push tags",
  },
  {
    key = "grl",
    fn = function(args)
      api.remote_list(args.ctx, function(remotes)
        if #remotes == 0 then
          vim.notify("No remotes configured", vim.log.levels.INFO)
          return
        end
        vim.ui.select(remotes, {
          prompt = "Git remotes (select to copy URL): ",
          format_item = function(item)
            return item.name .. "\t" .. item.url
          end,
        }, function(choice)
          if choice then
            pcall(vim.fn.setreg, "+", choice.url)
            vim.fn.setreg('"', choice.url)
            vim.notify("Copied URL for " .. choice.name .. ": " .. choice.url, vim.log.levels.INFO)
          end
        end)
      end, { on_notify = vim.notify })
    end,
    desc = "List git remotes",
  },
  {
    key = "gra",
    fn = function(args)
      vim.ui.input({ prompt = "New remote name: " }, function(name)
        if not name or vim.trim(name) == "" then
          return
        end
        vim.ui.input({ prompt = "Remote URL for " .. vim.trim(name) .. ": " }, function(url)
          if not url or vim.trim(url) == "" then
            return
          end
          api.remote_add(args.ctx, name, url, { on_notify = vim.notify })
        end)
      end)
    end,
    desc = "Add git remote",
  },
  {
    key = "grR",
    fn = helpers.with_remote(function(args)
      vim.ui.input({ prompt = "Rename remote '" .. args.remote .. "' to: ", default = args.remote }, function(new_name)
        if not new_name or vim.trim(new_name) == "" or vim.trim(new_name) == args.remote then
          return
        end
        api.remote_rename(args.ctx, args.remote, new_name, { on_notify = vim.notify })
      end)
      return true
    end, { prompt = "Select remote to rename: ", always_prompt = true }),
    desc = "Rename git remote",
  },
  {
    key = "grX",
    fn = helpers.with_remote(function(args)
      if vim.fn.confirm("Remove remote " .. args.remote, "&Yes\n&No", 2) ~= 1 then
        api.remote_remove(args.ctx, args.remote, { on_notify = vim.notify })
        return true
      end
      return false
    end, { prompt = "Select remote to remove: ", always_prompt = true }),
    desc = "Remove git remote",
  },
  {
    key = "gru",
    fn = helpers.with_remote(function(args)
      vim.ui.input({ prompt = "URL for remote '" .. args.remote .. "': ", default = args.remote_url or "" }, function(url)
        if not url or vim.trim(url) == "" then
          return
        end
        api.remote_set_url(args.ctx, args.remote, url, { on_notify = vim.notify })
      end)
      return true
    end, { prompt = "Select remote to update URL: ", always_prompt = true }),
    desc = "Set git remote URL",
  },
  {
    key = "ghb",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = function(args)
      require("jiejie.browse").open(args.ctx)
      return true
    end,
    desc = "Browse in web browser",
  },
  {
    key = "gho",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = function(args)
      require("jiejie.browse").open_pr(args.ctx)
      return true
    end,
    desc = "Open new PR in browser",
  },
  {
    key = "ghc",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = function(args)
      vim.ui.input({ prompt = "Checkout PR ID: " }, function(pr_id)
        if pr_id and vim.trim(pr_id) ~= "" then
          require("jiejie.browse").checkout_pr(args.ctx, vim.trim(pr_id))
        end
      end)
      return true
    end,
    desc = "Checkout PR by ID",
  },

  -- Status log filter maps {{{1
  {
    key = "s?",
    fn = function()
      api.show_help("s")
    end,
    desc = "View/filter help",
  },
  {
    key = "sA",
    fn = M.fns.s({ with_action = 2 ^ 7 }),
    desc = "Filter by author",
  },
  {
    key = "sa",
    fn = helpers.search_change(M.fns.s({ with_action = 2 ^ 6 })),
    desc = "Filter by author here",
  },
  {
    key = "sB",
    fn = M.fns.s({ with_action = 2 ^ 2, args = "::" }),
    desc = "View bookmark + all children",
  },
  {
    key = "sb",
    fn = M.fns.s({ with_action = 2 ^ 2, args = "+" }),
    desc = "View bookmark + direct children",
  },
  {
    key = { "sd", "sD" },
    fn = M.fns.s({ with_action = 2 ^ 5 }),
    desc = "Filter by description",
  },
  {
    key = "sf",
    fn = M.fns.s({ with_action = 2 ^ 3 }),
    visual = true,
    desc = "Filter by change or file",
  },
  {
    key = "sE",
    fn = helpers.search_change(M.fns.so({ vertical = true, log = buffer.BUFFER_TYPE.EVOLOG })),
    desc = "Open evolog (vertical)",
  },
  {
    key = "se",
    fn = helpers.search_change(M.fns.so({ log = buffer.BUFFER_TYPE.EVOLOG })),
    desc = "Open evolog (horizontal)",
  },
  {
    key = "sO",
    fn = M.fns.so({ vertical = true, log = buffer.BUFFER_TYPE.OPLOG }),
    desc = "Open oplog (vertical)",
  },
  {
    key = "so",
    fn = M.fns.so({ log = buffer.BUFFER_TYPE.OPLOG }),
    desc = "Open oplog (horizontal)",
  },
  {
    key = "sq",
    fn = M.fns.s({ with_action = 2 ^ 1 }),
    desc = "Close dynamic view",
  },
  {
    key = "sr",
    fn = M.fns.s({ with_action = 2 ^ 4 }),
    desc = "Filter by revset",
  },
  {
    key = "ss",
    fn = M.fns.s({ with_action = 2 ^ 0 }),
    desc = "Switch log view",
  },
  {
    key = "sT",
    fn = M.fns.s({ with_action = 2 ^ 2, tags = true, args = "::" }),
    desc = "View tag + all children",
  },
  {
    key = "st",
    fn = M.fns.s({ with_action = 2 ^ 2, tags = true, args = "+" }),
    desc = "View tag + direct children",
  },

  -- Miscellaneous maps {{{1
  {
    key = "cF",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.changes or #vargs.changes == 0 then
          vim.notify("No changes found in visual selection", vim.log.levels.WARN)
          return false
        end
        api.change_fix(vargs.ctx, vargs.changes, { all_lines = true, force = vargs.force, on_notify = vim.notify })
        return true
      end
      return helpers.search_change(function(args)
        api.change_fix(args.ctx, args.src_change, { all_lines = true, force = args.force, on_notify = vim.notify })
        return true
      end)(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Fix change(s) (--all-lines)",
  },
  {
    key = "cf",
    fn = helpers.with_visual_selection(function(vargs)
      if vargs.visual then
        if not vargs.changes or #vargs.changes == 0 then
          vim.notify("No changes found in visual selection", vim.log.levels.WARN)
          return false
        end
        api.change_fix(vargs.ctx, vargs.changes, { force = vargs.force, on_notify = vim.notify })
        return true
      end
      return helpers.search_change(function(args)
        api.change_fix(args.ctx, args.src_change, { force = args.force, on_notify = vim.notify })
        return true
      end)(vargs)
    end),
    with_force = true,
    visual = true,
    desc = "Fix change(s) (-s)",
  },
  {
    key = "gq",
    fn = M.fns.q({ close_current_window = false }),
    desc = "Close preview",
  },
  {
    key = "q",
    fn = M.fns.q({ close_current_window = true }),
    desc = "Close log window",
  },
  {
    key = ".",
    fn = M.fns["."](),
    visual = true,
    desc = "Cmd: : <file>",
  },
  {
    key = "!!",
    fn = M.fns["."]({ bang = true }),
    visual = true,
    desc = "Cmd: :! <file>",
  },
  {
    key = "g?",
    fn = function()
      api.show_help()
    end,
    desc = "Show help",
  },
  {
    key = "R",
    fn = M.fns.R,
    desc = "Reload log",
  },
  {
    key = "U",
    --- @type fun(args?: WithArgs): boolean Callback function
    fn = function(args)
      api.cli(args.ctx, "workspace", {
        args = { "update-stale" },
        on_notify = vim.notify,
        on_exit = function()
          require("jiejie.log_dirty_check").reload_affected(args.ctx.root)
        end,
      })
      return true
    end,
    desc = "Update stale working copy",
  },
  {
    key = "<C-a>",
    fn = M.fns.ctrl_a(),
    desc = "Show more revisions",
  },
  {
    key = "<C-x>",
    fn = M.fns.ctrl_a({ negate = true }),
    desc = "Show fewer revisions",
  },
  {
    key = "<C-c>",
    fn = M.fns.ctrl_c,
    desc = "Stop running command",
  },
}

--- @type table<number, {key: string, group: string, visual?: boolean, with_force?: boolean, trigger?: boolean}>
M.groups = {
  { key = "[", group = "Previous", trigger = false },
  { key = "]", group = "Next", trigger = false },
  { key = "!", group = "Force", visual = true },
  { key = "c", group = "Commit", visual = true, with_force = true },
  { key = "cb", group = "Bookmark", with_force = true },
  { key = "cr", group = "Merge", visual = true, with_force = true },
  { key = "ct", group = "Tag" },
  { key = "d", group = "Diff" },
  { key = "g", group = "Git / Workspace", visual = true, trigger = false },
  { key = "!g", group = "Force: Split", visual = true },
  { key = "gr", group = "Git remote" },
  { key = "gs", group = "Git push" },
  { key = "gh", group = "Hub / PR" },
  { key = "gw", group = "Workspace" },
  { key = "p", group = "Duplicate", visual = true },
  { key = "r", group = "Rebase", visual = true, with_force = true },
  { key = "rb", group = "Rebase onto bookmark", visual = true, with_force = true },
  { key = "rt", group = "Rebase onto trunk()", visual = true, with_force = true },
  { key = "rT", group = "Rebase onto tag", visual = true, with_force = true },
  { key = "s", group = "View / Filter", visual = true },
  { key = "y", group = "Yank / Copy", visual = true },
}

return M
