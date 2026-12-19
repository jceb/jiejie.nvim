--- System API
local M = {}

--- Execute command with arguments
--- @param ctx Context Context
--- @param cmd string Command
--- @param opts? {args?: string[], sys_opts?: vim.SystemOpts, on_exit?: fun(out: vim.SystemCompleted), error_on_failure?: boolean, notify_on_failure?: boolean, set_busy_lock?: boolean} Options
--- - args? string[] List of CLI arguments
--- - sys_opts? vim.SystemOpts Options to the CLI
--- - on_exit? fun(out: vim.SystemCompleted) Options to the CLI
--- - error_on_failure? boolean Throws an error if command fails, default true
--- - notify_on_failure? boolean Display an error message when a failure occurs, default false
--- - set_busy_lock? boolean Lock jj workspace as busy, default false
--- @return table? result, string? err
function M.exec(ctx, cmd, opts)
  local context = require("jiejie.context")
  local lopts = opts or {}
  if ctx and ctx.root and context.is_busy_locked(ctx.root) and lopts.set_busy_lock ~= false then
    context.notify_busy(ctx.root)
    return nil, "Workspace is busy"
  end
  local command = vim.list_extend({ cmd }, lopts.args or {})
  local cmd_label = table.concat(command, " ")
  local lock = lopts.set_busy_lock == true
  context.set_busy(ctx, cmd_label, lock)

  local user_on_exit = lopts.on_exit
  local exec_ref
  local wrapped_on_exit = user_on_exit and function(out)
    context.unregister_job(ctx, exec_ref)
    context.clear_busy(ctx, lock)
    user_on_exit(out)
  end or nil

  local ok, exec = pcall(
    vim.system,
    command,
    vim.tbl_extend("keep", {
      text = true,
      cwd = ctx.root,
      env = vim.tbl_extend("keep", { LANG = "C" }, lopts.sys_opts and lopts.sys_opts.env or {}),
    }, lopts.sys_opts or {}),
    wrapped_on_exit
  )
  exec_ref = exec
  if not ok then
    context.clear_busy(ctx, lock)
    return nil, tostring(exec)
  end
  if user_on_exit then
    context.register_job(ctx, exec, cmd_label, function()
      pcall(exec.kill, exec, 15)
    end)
    return exec
  end
  local wait_ok, out = pcall(function()
    return exec:wait()
  end)
  context.clear_busy(ctx, lock)
  if not wait_ok then
    return nil, tostring(out)
  end
  if out and out.code ~= 0 then
    local err_msg = "Command failed with non-zero exit code: " .. out.code .. "\n\t" .. cmd_label
    if lopts.notify_on_failure then
      vim.notify((out.stdout or "") .. "\n" .. (out.stderr or ""), vim.log.levels.ERROR)
    end
    if lopts.error_on_failure ~= false then
      return nil, err_msg
    end
  end
  vim.schedule(function()
    vim.cmd.checktime() -- align vim's buffer status with the file system
  end)
  return out
end

--- Execute an interactive command in a new terminal split
--- @param ctx Context Context
--- @param cmd string Command
--- @param opts? {args?: string[], env?: table<string, string>, on_exit?: fun(out: {code: integer})} Options
--- - args? string[] List of CLI arguments
--- - env? table<string, string> Extra environment variables
--- - on_exit? fun(out: {code: integer}) Callback invoked when the terminal process exits
--- @return integer? job_id, string? err
function M.term(ctx, cmd, opts)
  local context = require("jiejie.context")
  if ctx and ctx.root and context.is_busy_locked(ctx.root) then
    context.notify_busy(ctx.root)
    return nil, "Workspace is busy"
  end
  local lopts = opts or {}
  local command = vim.list_extend({ cmd }, lopts.args or {})
  local cmd_label = table.concat(command, " ")
  context.set_busy(ctx, cmd_label, true) -- always locking

  local prev_win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.cmd.split()
  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, buf)
  vim.bo[buf].bufhidden = "wipe"
  local job_id_ref
  local ok, job_id = pcall(vim.fn.jobstart, command, {
    term = true,
    cwd = ctx.root,
    env = lopts.env,
    on_exit = function(_, code, _)
      context.unregister_job(ctx, job_id_ref)
      context.clear_busy(ctx, true)
      vim.schedule(function()
        if code == 0 then
          if vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_win_close(win, true)
          end
          if vim.api.nvim_win_is_valid(prev_win) then
            vim.api.nvim_set_current_win(prev_win)
          end
        end
        if lopts.on_exit then
          lopts.on_exit({ code = code })
        end
      end)
    end,
  })
  job_id_ref = job_id
  if not ok or job_id <= 0 then
    context.clear_busy(ctx, true)
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
    return nil, not ok and tostring(job_id) or ("Failed to start terminal command: " .. cmd_label)
  end
  context.register_job(ctx, job_id, cmd_label, function()
    pcall(vim.fn.jobstop, job_id)
  end)
  vim.cmd.startinsert()
  return job_id
end

return M
