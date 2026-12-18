local parsers = require("jiejie.parsers")
local log_buffer_helpers = require("jiejie.log_buffer_helpers")

--- Operations that help with extracting data from the evolution log buffer
local M = {}

--- Search change at position
--- @param fn fun(args?: WithArgs): boolean Callback function
--- @param opts? WithOpts | {search_downwards?: boolean, linenr_from_file?: boolean, linenr_offset?: number} Options
--- @return function
function M.search_change(fn, opts)
  return log_buffer_helpers.search_change(fn, vim.tbl_extend("keep", opts or {}, { parse_change = parsers.parse_evolog_change }))
end

return M
