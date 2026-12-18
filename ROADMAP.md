# Roadmap

## Priority 1

- [ ] Show conflicts in file names, see
      <https://github.com/jj-vcs/jj/issues/1111>
- [ ] Commands: make `cM` accept multiple inputs (already implemented?)

## Priority 2

- [ ] Docs: make video showing how to use jiejie and which-key for help with
      keybindings
- [ ] Evolog: make evolog work like the status log with `=`, file editing, etc.

## Priority 3

### Commands & Features

- [ ] Commands: `sign`, `unsign`, and sign-off commit
- [ ] Commands: `Jj toggle` to toggle the visibility of the log status window
- [ ] Commands: `resolve`
- [ ] Commands: `prev` and `next` (`<p`, `>n`; `>>` and `<<` already provide
      similar functionality)
- [ ] Commands: `sparse`
- [ ] Commands: `simplify-parents`
- [ ] Commands: `parallelize`
- [ ] Commands: `interdiff`
- [ ] Commands: `Jedit` directories
- [ ] Commands: `:Jgrep` for loading commit history into the quickfix list
- [ ] Commands: `:Jcd` / `:Jlcd` to change directory relative to the repository
      (`:cd` / `:lcd`)
- [ ] Commands: completion for `:Jj` command
- [ ] Commands: verbose mode for displaying executed `jj` commands
- [ ] Log: add `cT` mapping to create a merge commit with a tag
- [ ] Log: display conflict status of files (`log --types`, currently
      incompatible with `--summary`)
- [ ] Log: display signature status
- [ ] Statusline: provide statusline integration (file name, diff id, change id)

### Navigation, UX & Mappings

- [ ] Log: improve cursor positioning by computing an expected new position,
      e.g. via `search()`
- [ ] Log: navigation should open folds
- [ ] Mapping: `.` — make mappings repeatable
- [ ] Navigation: implement hunk navigation (`[c`, `]c`)
- [ ] Navigation: implement end-of-section navigation (`[]`, `][`)

## Tech Debt & Testing

### Open Bugs & FIXMEs

- [ ] `lua/jiejie/log_buffer_helpers.lua`: Investigate why
      `jj bookmark list -r ::` and `jj bookmark list` return different results
      (`FIXME`)
- [ ] `lua/jiejie/log_buffer_mappings.lua`: Detect untracked local
      bookmarks/tags on remotes for `cbk` / `ctk` instead of limiting to
      `limit_to_change` (`FIXME`)

### Architecture & Refactoring

- [ ] `lua/jiejie/log_buffer_mappings.lua`: Split the ~3,000-line file into
      focused mapping modules (navigation, change ops, bookmarks/tags,
      git/workspace)
- [ ] Refactor: follow Lua's style of returning errors

### Testing

- [ ] `tests/jiejie_spec.lua`: Add tests for `notify_immutable` and `Jdiffsplit`
      / `Jlog`

---

## Completed

<details>
<summary>Features, Commands & Configuration</summary>

- [x] Basic feature: Display log in window
- [x] Basic feature: Make `J` / `Jj` a simple wrapper for `jj` CLI
- [x] Basic feature: Display file changes as diff inside the log window
      (parallel async `=` loading via `vim.async` and preserving open diffs
      across log reloads with `commit_id` caching)
- [x] Commands: `describe`, `edit`, `squash`, `commit`, `new`, `abandon`,
      `restore`, `revert`, `rebase`, `duplicate`, `bookmark`, `tag`, `advance`,
      `absorb`, `metaedit`, `fix`, `evolog`, `oplog`, `diff`, `Jedit`, `Jblame`
      / `gb`, `:JcLog` / `:JlLog`, `:Jbrowse`, `:Jpr` / `:Jpr checkout`
- [x] Commands: convenience diff-mode `diffget`/`diffput` mappings
      (`d1o`..`d4o`, `d1p`..`d4p`)
- [x] Commands: new with multiple ancestors (`ci`, `ca`), merge (`cm`), `cN`,
      interactive terminal `split` & granular `squash`, visual mode support,
      force (`!`) prefix, `yy`/`yc`/`yC`, `K` preview, `o`/`O` splits, workspace
      management, git push/pull with multiple origins
- [x] Log: changed files, jump to file, adjust revision count, toggle views
      (`detached_heads()`, dynamic views), author/description filters,
      `excluded_revset`, shifting commits (`<<`, `>>`), auto-reload on
      file/buffer changes, `!!` force-repeat
- [x] Navigation: `(`, `)`, `{`, `}`, `[[`, `]]`, `[m`, `]m` unified across
      status log, oplog, and evolog
- [x] Configuration: `default_view`, `dynamic_views`, `log_revisions`,
      `excluded_revset`, `browse`, `mappings` (per-buffer and global overrides,
      `<Plug>` bindings)
- [x] Syntax: Lua syntax definitions (`syntax/*.lua`) with distinct MADRC file
      status highlighting

</details>

<details>
<summary>Bugs, Concurrency, Performance & Refactoring</summary>

- [x] Support file names without leading pipe sign and with a `~` sign:

```
@  oy	†‡commit message⌠⌡∫∬∮∴xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx∵ user@example.com∶∷bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb∼ current working copy∾1
│  M file1.txt
~  M file2.txt
   M file3.txt
```

- [x] `lua/jiejie/system.lua`: Fix tautology in `M.exec` so
      `error_on_failure = false` is respected
- [x] `lua/jiejie/api.lua`: Fix `notify_immutable` return value, duplicate
      `M.CHANGE_STATUS` enum, missing `return` in `M.reload`,
      `M.reload_or_error` fallthrough, `run_on_buf` precedence/trailing-slash
      matching, and move all `vim.notify` calls out to frontend callers
- [x] `lua/jiejie/buffer.lua`: Fix swapped `readonly`/`modifiable` restoration
      in `M.buf_set_lines` and `M.focus` evolog setup type
- [x] `lua/jiejie/commands.lua`: Fix `M.Jdiffsplit` (`api.SPLIT_DIRECTION`,
      `change =`) and `M.Jlog` (`file.change_id`)
- [x] `lua/jiejie/log_dirty_check.lua`: Fix `M.dirty_clear` bitmask clearing
- [x] `lua/jiejie/log_view.lua`: Preserve active `jiejie_log_view` across
      reloads
- [x] `lua/jiejie/log.lua` & `lua/jiejie/log_buffer.lua`: Scope `BufWritePost`
      to `vim.b[ev.buf]`, fire `BufReadPost` after async `load()`, fix
      `vim.wo[winid][0]` indexing, guard `winbar` with `nvim_win_is_valid`,
      remove redundant 0.13 version checks
- [x] `lua/jiejie/log.lua`: Trigger `do_dirty_check()` and resolve
      `vim.b.jiejie_root` in `ShellCmdPost` so log buffers reload when `!`
      commands are executed
- [x] `lua/jiejie/parsers.lua`: Support omitted `,count` in `M.parse_hunk`,
      remove synchronous `jj workspace root` from `M.parse_url`, return
      unescaped URLs from `M.join_url`
- [x] `lua/jiejie/jujutsu.lua`: Rename `ignore_immtuable` to `ignore_immutable`,
      close FDs in `create_dummy_editor`, return `nil` from `M.get_root` on
      error, clean up `NOT_BUSY_SUBCMDS`, avoid mutating `opts.args`
- [x] `lua/jiejie/context.lua` & `lua/jiejie/system.lua`: Track `BUSY_LOCK` and
      `BUSY_INDICATOR` independently, align `sync_busy`, store contexts in
      module-local table
- [x] `lua/jiejie/api.lua` & `lua/jiejie/timer.lua`: Cancel `start_dummy_editor`
      polling timer on early exit; guard `clear_interval` with
      `not timer:is_closing()`
- [x] `lua/jiejie/annotate.lua`: Avoid re-registering keymaps/`which-key` on
      reload and clean up `src_to_blame` on `WinClosed`
- [x] `lua/jiejie/log.lua` & `lua/jiejie/browse.lua`: Parallelize async `jj` CLI
      calls with `vim.async`
- [x] `lua/jiejie/oplog_buffer_helpers.lua` &
      `lua/jiejie/evolog_buffer_helpers.lua`: Deduplicate `search_change` with
      `log_buffer_helpers.lua`
- [x] `lua/jiejie/log_buffer_helpers.lua`: Verify target change IDs and
      construct `Change` objects in `with_target_change`
- [x] `lua/jiejie/api.lua` & `lua/jiejie/buffer.lua`: Pass resolved
      `ctx.workspace` to `parsers.join_url`
- [x] `lua/jiejie/log.lua`, `oplog.lua`, `evolog.lua`, `api.lua`: Replace
      `error(...)` in async callbacks with `vim.notify` / `on_notify`
- [x] `lua/jiejie/log_diff.lua`: Scope `jiejie_diff_expansion` to
      `vim.b[ctx.buf]` and use `nvim_get_current_tabpage()` directly
- [x] `lua/jiejie/log_buffer_mappings.lua`: Remove stray `vim.print()` in `cn`
- [x] `tests/jiejie_spec.lua`: Add tests for `parse_hunk`, `system.exec`,
      `dirty_clear`, `log_view`, `buf_set_lines`, `reload_or_error`,
      `ignore_immutable`, oplog/evolog navigation, parallel `toggle_diff`, and
      `resolve_mapping_keys`

</details>
