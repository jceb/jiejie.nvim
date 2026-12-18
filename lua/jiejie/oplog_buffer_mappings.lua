local api = require("jiejie.api")
local log_buffer_mappings = require("jiejie.log_buffer_mappings")
local helpers = require("jiejie.oplog_buffer_helpers")
local parsers = require("jiejie.parsers")
local buffer = require("jiejie.buffer")

--- Log buffer mappings
local M = {}

--- @type table<string, fun(opts?: {}): fun()>
M.fns = {
  --
}

--- @type table<number, {key: string, fn: fun(args?: WithArgs), desc: string, with_force: boolean, with_allow_backwards?: boolean}>
M.nmaps = {
  --

  -- Navigation maps {{{1
  {
    key = "<CR>",
    --- @param args WithOpArgs
    fn = helpers.search_change(function(args)
      if args.src_change.status == "@" then
        vim.notify("Repository is at the current operation, no need to revert it", vim.log.levels.WARN)
        return false
      end
      api.operation_restore(args.ctx, args.src_change, { on_notify = vim.notify })
      return true
    end),
    desc = "Restore operation",
  },
  {
    key = "K",
    fn = helpers.search_change(function(args)
      args.src_change.current_working_copy = false -- force the revision to be displayed
      api.object_edit(args.ctx, nil, args.src_change, { edit_cmd = vim.cmd.pedit, is_oprev = true })
      return true
    end),
    desc = "Preview operation",
  },
  {
    key = "(",
    fn = log_buffer_mappings.fns["]"]({
      key = "(",
      search_downwards = false,
      to_every_section = true,
      search_change = helpers.search_change,
      parse_change = parsers.parse_oplog_change,
    }),
    desc = "Jump to previous section",
  },
  {
    key = ")",
    fn = log_buffer_mappings.fns["]"]({
      key = ")",
      search_downwards = true,
      to_every_section = true,
      search_change = helpers.search_change,
      parse_change = parsers.parse_oplog_change,
    }),
    desc = "Jump to next section",
  },
  {
    key = "{",
    fn = log_buffer_mappings.fns["]"]({
      key = "{",
      search_downwards = false,
      to_change = true,
      search_change = helpers.search_change,
      parse_change = parsers.parse_oplog_change,
    }),
    desc = "Jump to previous operation",
  },
  {
    key = "}",
    fn = log_buffer_mappings.fns["]"]({
      key = "}",
      search_downwards = true,
      to_change = true,
      search_change = helpers.search_change,
      parse_change = parsers.parse_oplog_change,
    }),
    desc = "Jump to next operation",
  },
  {
    key = "[[",
    fn = log_buffer_mappings.fns["]"]({
      key = "[[",
      search_downwards = false,
      search_change = helpers.search_change,
      parse_change = parsers.parse_oplog_change,
    }),
    desc = "Jump to previous section",
  },
  {
    key = "]]",
    fn = log_buffer_mappings.fns["]"]({
      key = "]]",
      search_downwards = true,
      search_change = helpers.search_change,
      parse_change = parsers.parse_oplog_change,
    }),
    desc = "Jump to next section",
  },

  -- Operation log filter maps {{{1
  {
    key = "sO",
    fn = log_buffer_mappings.fns.so({ vertical = true, log = buffer.BUFFER_TYPE.LOG }),
    desc = "Open log (vertical)",
  },
  {
    key = "so",
    fn = log_buffer_mappings.fns.so({ log = buffer.BUFFER_TYPE.LOG }),
    desc = "Open log (horizontal)",
  },

  -- Miscellaneous maps {{{1
  {
    key = "g?",
    fn = function()
      api.show_help(nil, { buffer_type = buffer.BUFFER_TYPE.OPLOG })
    end,
    desc = "Show help",
  },

  -- Miscellaneous maps {{{1
  {
    key = "q",
    fn = log_buffer_mappings.fns.q({ close_current_window = true }),
    desc = "Close oplog window",
  },
  {
    key = "R",
    fn = log_buffer_mappings.fns.R,
    desc = "Reload oplog",
  },
  {
    key = "<C-a>",
    fn = log_buffer_mappings.fns.ctrl_a(),
    desc = "Show more revisions",
  },
  {
    key = "<C-x>",
    fn = log_buffer_mappings.fns.ctrl_a({ negate = true }),
    desc = "Show fewer revisions",
  },
  {
    key = "<C-c>",
    fn = log_buffer_mappings.fns.ctrl_c,
    desc = "Stop running command",
  },
}

--- @type table<number, {key: string, group: string, visual?: boolean, with_force?: boolean, trigger?: boolean}>
M.groups = {
  { key = "g", group = "Help", trigger = false },
  { key = "s", group = "Log" },
}

return M
