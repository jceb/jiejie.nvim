--- Shared helpers for Lua syntax definitions
local M = {}

local function quote_pattern(pat)
  local delims = { "/", "~", "#", "!", "|" }
  for _, d in ipairs(delims) do
    if not pat:find(d, 1, true) then
      return d .. pat .. d
    end
  end
  return "/" .. pat:gsub("/", "\\/") .. "/"
end

--- Initialize buffer-local syntax if not already set.
--- @return boolean should_continue
function M.begin()
  if vim.b.current_syntax then
    return false
  end
  vim.cmd.syntax("sync fromstart")
  vim.cmd.syntax("spell notoplevel")
  return true
end

--- Finish buffer-local syntax definition.
--- @param name string
function M.finish(name)
  vim.b.current_syntax = name
end

--- Include Vim's built-in diff syntax as `@jiejieDiff`.
function M.include_diff()
  vim.cmd("syntax include @jiejieDiff syntax/diff.vim")
end

--- Define a `syntax match` rule.
--- @param group string
--- @param pattern string
--- @param opts? {contained?: boolean, containedin?: string|string[], contains?: string|string[], conceal?: boolean, nextgroup?: string|string[], skipwhite?: boolean, skipnl?: boolean}
function M.match(group, pattern, opts)
  local lopts = opts or {}
  local parts = { "syntax", "match", group, quote_pattern(pattern) }
  if lopts.contained then
    table.insert(parts, "contained")
  end
  if lopts.containedin then
    local val = type(lopts.containedin) == "table" and table.concat(lopts.containedin, ",") or lopts.containedin
    table.insert(parts, "containedin=" .. val)
  end
  if lopts.contains then
    local val = type(lopts.contains) == "table" and table.concat(lopts.contains, ",") or lopts.contains
    table.insert(parts, "contains=" .. val)
  end
  if lopts.conceal then
    table.insert(parts, "conceal")
  end
  if lopts.nextgroup then
    local val = type(lopts.nextgroup) == "table" and table.concat(lopts.nextgroup, ",") or lopts.nextgroup
    table.insert(parts, "nextgroup=" .. val)
  end
  if lopts.skipwhite then
    table.insert(parts, "skipwhite")
  end
  if lopts.skipnl then
    table.insert(parts, "skipnl")
  end
  vim.cmd(table.concat(parts, " "))
end

--- Define a `syntax region` rule.
--- @param group string
--- @param opts {start: string, ["end"]: string, contained?: boolean, containedin?: string|string[], contains?: string|string[], fold?: boolean, keepend?: boolean}
function M.region(group, opts)
  local parts = {
    "syntax",
    "region",
    group,
    "start=" .. quote_pattern(opts.start),
    "end=" .. quote_pattern(opts["end"]),
  }
  if opts.contained then
    table.insert(parts, "contained")
  end
  if opts.containedin then
    local val = type(opts.containedin) == "table" and table.concat(opts.containedin, ",") or opts.containedin
    table.insert(parts, "containedin=" .. val)
  end
  if opts.contains then
    local val = type(opts.contains) == "table" and table.concat(opts.contains, ",") or opts.contains
    table.insert(parts, "contains=" .. val)
  end
  if opts.keepend then
    table.insert(parts, "keepend")
  end
  if opts.fold then
    table.insert(parts, "fold")
  end
  vim.cmd(table.concat(parts, " "))
end

--- Define default highlight links.
--- @param map table<string, string>
function M.links(map)
  for group, target in pairs(map) do
    vim.api.nvim_set_hl(0, group, { link = target, default = true })
  end
end

--- Common header section with `†...‡` emphasized mapping support.
--- @param mapping_pattern? string
function M.define_header_section(mapping_pattern)
  M.region("jiejieHeadSection", { start = "^[A-Za-z ]\\+:", ["end"] = "^$", fold = true })
  M.match("jiejieHeader", "^[A-Za-z ]\\+:", {
    contained = true,
    containedin = "jiejieHeadSection",
    nextgroup = "jiejieHeaderMapping",
    skipwhite = true,
  })
  M.match("jiejieHeaderMapping", mapping_pattern or "[^ ]\\+", { contained = true, nextgroup = "jiejieHeaderValue" })
  M.match("jiejieHeaderValue", "[^†]*", { contained = true, nextgroup = "jiejieHeaderValueEmphasis" })
  M.match("jiejieHeaderValueEmphasis", "†", { contained = true, conceal = true, nextgroup = "jiejieHeaderValueEmphasized" })
  M.match("jiejieHeaderValueEmphasized", "[^‡]\\+", { contained = true, nextgroup = "jiejieHeaderValueReset" })
  M.match("jiejieHeaderValueReset", "‡", { contained = true, conceal = true, nextgroup = "jiejieHeaderValue" })
end

--- Define Conventional Commits syntax rules (`type[(scope)][!]: subject` + `#123` issue refs).
--- @param message_group string Group name for the message body after `: `
--- @param forbidden_chars? string Characters not allowed inside scope (e.g. `"⌠"`)
function M.define_conventional_commit(message_group, forbidden_chars)
  local scope_neg = ")" .. (forbidden_chars or "")
  local lookahead = [[\ze\%(([^]] .. scope_neg .. [[]\+)\)\?!\?: ]]
  M.match("jiejieConventionalType", "[A-Za-z][A-Za-z0-9_-]*" .. lookahead, {
    contained = true,
    nextgroup = { "jiejieConventionalScopeOpen", "jiejieConventionalBreaking", "jiejieConventionalColon" },
  })
  M.match("jiejieConventionalScopeOpen", "(", {
    contained = true,
    nextgroup = "jiejieConventionalScope",
  })
  M.match("jiejieConventionalScope", "[^" .. scope_neg .. "]\\+", {
    contained = true,
    nextgroup = "jiejieConventionalScopeClose",
  })
  M.match("jiejieConventionalScopeClose", ")", {
    contained = true,
    nextgroup = { "jiejieConventionalBreaking", "jiejieConventionalColon" },
  })
  M.match("jiejieConventionalBreaking", "!", {
    contained = true,
    nextgroup = "jiejieConventionalColon",
  })
  M.match("jiejieConventionalColon", ": ", {
    contained = true,
    nextgroup = message_group,
  })
  M.match("jiejieIssueRef", [[#\d\+]], { contained = true })
end

M.CONVENTIONAL_LINKS = {
  jiejieConventionalType = "Keyword",
  jiejieConventionalScopeOpen = "Delimiter",
  jiejieConventionalScope = "Type",
  jiejieConventionalScopeClose = "Delimiter",
  jiejieConventionalBreaking = "Error",
  jiejieConventionalColon = "Delimiter",
  jiejieIssueRef = "Number",
}

M.HEADER_LINKS = {
  jiejieHeader = "Identifier",
  jiejieHeaderMapping = "Special",
  jiejieHeaderValue = "Comment",
  jiejieHeaderValueEmphasized = "Debug",
}

M.FILE_LINKS = {
  jiejieFileModified = "Changed",
  jiejieFileDeleted = "Removed",
  jiejieFileAdded = "Added",
  jiejieFileRenamed = "Type",
  jiejieFileCopied = "Type",
}

return M
