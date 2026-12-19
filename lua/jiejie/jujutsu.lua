local system = require("jiejie.system")

--- Jujutse CLI API
local M = {}

--- Add --ignore-immutable flag to the list of arguments when force is true.
--- @param args string[] List of arguments
--- @param opts? {force?: boolean} Options
--- - force If true, --ignore-immutable flag is added
--- @return string[]
function M.ignore_immutable(args, opts)
  local lopts = opts or {}
  if lopts.force then
    table.insert(args, "--ignore-immutable")
  end
  return args
end

--- Add --allow-backwards flag to the list of arguments when force is true.
--- @param args string[] List of arguments
--- @param opts? {force?: boolean} Options
--- - force If true, --ignore-immutable flag is added
--- @return string[]
function M.allow_backwards(args, opts)
  local lopts = opts or {}
  if lopts.force then
    table.insert(args, "--allow-backwards")
  end
  return args
end

local NOT_BUSY_SUBCMDS = {
  { "bookmark", "list" },
  { "branch", "list" },
  { "config", "get" },
  { "config", "list" },
  { "config", "path" },
  { "diff" },
  { "evolog" },
  { "file", "annotate" },
  { "file", "list" },
  { "file", "search" },
  { "file", "show" },
  { "git", "remote", "list" },
  { "git", "root" },
  { "interdiff" },
  { "log" },
  { "operation", "diff" },
  { "operation", "log" },
  { "operation", "show" },
  { "resolve", "--list" },
  { "root" },
  { "status" },
  { "tag", "list" },
  { "util", "diff" },
  { "version" },
  { "workspace", "list" },
  { "workspace", "root" },
}

--- Execute jj CLI with arguments
--- @param ctx Context Context
--- @param cmd string Sub command
--- @param opts? {args: string[], sys_opts?: vim.SystemOpts, on_exit?: fun(out: vim.SystemCompleted), error_on_failure?: boolean, notify_on_failure?: boolean} Options
--- - args? string[] List of CLI arguments
--- - sys_opts? vim.SystemOpts Options to the CLI
--- - on_exit? fun(out: vim.SystemCompleted) Options to the CLI
--- - error_on_failure? boolean Throws an error if command fails, default true
--- - notify_on_failure? boolean Display an error message when a failure occurs, default false
--- @return table?
function M.cli(ctx, cmd, opts)
  local lopts = opts and vim.tbl_extend("force", {}, opts) or {}
  lopts.args = vim.list_extend(vim.list_extend({ cmd }, lopts.args or {}), {
    "--no-pager",
    "--color",
    "never",
  })
  local subcmd = { lopts.args[1], lopts.args[2], lopts.args[3] }
  ---@diagnostic disable-next-line: inject-field set_busy is allowed and only set here
  lopts.set_busy_lock = true
  for _, _subcmd in ipairs(NOT_BUSY_SUBCMDS) do
    if _subcmd[1] and _subcmd[1] == subcmd[1] then
      if _subcmd[2] == nil or _subcmd[2] == subcmd[2] then
        if _subcmd[3] == nil or _subcmd[3] == subcmd[3] then
          ---@diagnostic disable-next-line: inject-field set_busy is allowed and only set here
          lopts.set_busy_lock = false
          break
        end
      end
    end
  end
  return system.exec(ctx, "jj", lopts)
end

--- Execute an interactive jj CLI command in a terminal split
--- @param ctx Context Context
--- @param cmd string Sub command
--- @param opts? {args: string[], env?: table<string, string>, on_exit?: fun(out: {code: integer})} Options
--- @return integer?
function M.term(ctx, cmd, opts)
  local lopts = opts and vim.tbl_extend("force", {}, opts) or {}
  lopts.args = vim.list_extend({ cmd }, lopts.args or {})
  return system.term(ctx, "jj", lopts)
end

--- @class Editor
--- @field script string Path to dummy editor script
--- @field delete function Delete editor script and all other related files
--- @field exit function Terminate editor
--- @field get_edited_file function File that contains the name of the file that shall be edited

--- Create a dummy editor that will be executed by jj
--- @return Editor? editor, string? err
function M.create_dummy_editor()
  local fd, editorScript, err_msgx = vim.uv.fs_mkstemp((vim.env.TMPDIR or "/tmp") .. "/jj_editor_XXXXXX")
  if fd == nil or err_msgx then
    return nil, err_msgx or "Failed to create temporary editor script"
  end
  assert(vim.uv.fs_close(fd))
  local exitFile = editorScript .. ".exit"
  local editedFile = editorScript .. ".edit"
  assert(vim.uv.fs_chmod(editorScript, tonumber("700", 8)))
  fd = assert(vim.uv.fs_open(editorScript, "w", tonumber("700", 8)))
  local editorScriptContent = string.gsub(
    string.gsub(
      [[#!/bin/sh
set -eux
[ -f "$JIEJIE_EXIT" ] && cat "$JIEJIE_EXIT" >&2 && exit 1
echo "$1" > "$JIEJIE_EDIT"
while [ -f "$JIEJIE_EDIT" ] && [ ! -f "$JIEJIE_EXIT" ]; do sleep 0.05 2>/dev/null || sleep 1; done
rm -f "$JIEJIE_EDIT" "$JIEJIE_EXIT"
exit 0]],
      "$JIEJIE_EXIT",
      exitFile
    ),
    "$JIEJIE_EDIT",
    editedFile
  )
  assert(vim.uv.fs_write(fd, editorScriptContent))
  assert(vim.uv.fs_close(fd))
  return {
    script = editorScript,
    delete = function()
      vim.uv.fs_unlink(exitFile)
      vim.uv.fs_unlink(editedFile)
      vim.uv.fs_unlink(editorScript)
    end,
    -- Exit editor
    exit = function()
      local exit_fd = assert(vim.uv.fs_open(exitFile, "w", tonumber("600", 8)))
      assert(vim.uv.fs_close(exit_fd))
    end,
    --- Returns the edited file name or nil if the file doesn't exist, yet
    --- @return string?
    get_edited_file = function()
      local stat, err_name = vim.uv.fs_stat(editedFile)
      if not stat or err_name then
        return
      end
      ---@diagnostic disable-next-line: redefined-local
      local fd, err_name = vim.uv.fs_open(editedFile, "r", tonumber("600", 8))
      if not fd or err_name then
        return
      end
      ---@diagnostic disable-next-line: redefined-local
      local data, err_name = vim.uv.fs_read(fd, stat.size)
      vim.uv.fs_close(fd)
      if not data or err_name then
        return
      end
      return vim.trim(vim.split(data, "\n")[1])
    end,
  }
end

--- Returns jj's root directory
--- @param directory? string Starting directory for search. If not present, start looking in the directory of the currently
--- @param err_notify? boolean Send notification is change is not found
--- @param err_continue? boolean Continue execution callback execution on error
--- open file
--- @return string? root, string? err
function M.get_root(directory, err_notify, err_continue)
  local cwd = directory or vim.fn.expand("%:p:h")
  local repo_stats = vim.uv.fs_stat(cwd)
  if repo_stats == nil or repo_stats.type ~= "directory" then
    cwd = vim.fn.getcwd()
  end
  local res = vim
    .system({ "jj", "workspace", "root" }, {
      text = true,
      cwd = cwd,
      env = { LANG = "C" },
    })
    :wait()
  if res.code ~= 0 then
    local err_msg = "Error finding workspace:\n" .. (res.stderr or "")
    if not err_continue and err_notify then
      vim.notify(err_msg, vim.log.levels.ERROR)
    end
    return nil, err_msg
  end
  return vim.trim(res.stdout)
end

return M
