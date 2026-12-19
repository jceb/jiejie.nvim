# Roadmap

## Priority 1

- [ ] Log: add `cT` mapping to create a merge commit with a tag

## Priority 2

- [ ] Docs: make video showing how to use jiejie and which-key for help with
      keybindings
- [ ] Evolog: make evolog work like the status log with `=`, file editing, etc.

## Priority 3

### Commands & Features

- [ ] Commands: sign-off commit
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
- [ ] Log: display conflict status of files (`log --types`, currently
      incompatible with `--summary`), see
      <https://github.com/jj-vcs/jj/issues/1111>

### Navigation, UX & Mappings

- [ ] Log: improve cursor positioning by computing an expected new position,
      e.g. via `search()`
- [ ] Log: navigation should open folds
- [ ] Mapping: `.` — make mappings repeatable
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

### Testing

- [ ] `tests/jiejie_spec.lua`: Add tests for `notify_immutable` and `Jdiffsplit`
      / `Jlog`

## Ideas & Suggestions (Inspired by Jujutsu & vim-fugitive)

### From Jujutsu (`jj`)

- [x] **Conflict resolution workflow**: `:Jconflicts` to populate quickfix with
      conflicted files, `]x` / `[x` to jump between conflict markers, and a
      built-in 3-way Neovim merge view (`jj resolve` integration),
  - `:Jconflicts` / `:Jlconflicts`, `:Jresolve` (3-way merge view with
    `d1o`/`d3o` and `[x`/`]x` conflict navigation)
- [ ] **Divergent change helper**: dedicated action on divergent changes (`??`)
      to interdiff the divergent commits side-by-side and abandon the unwanted
      copy
- [ ] **Operation log inline diffs**: support `=` in `:J oplog`
      (`jj operation
      diff`) to expand operation changes inline
- [ ] **`jj bisect` workflow**: start/mark `good`/`bad`/`skip`/`reset` directly
      from the log buffer
- [ ] **File permissions (`jj file chmod`)**: toggle executable bit (`x`/`n`) on
      files from the log buffer
- [ ] **Remote management (`jj git remote`)**: add, remove, rename, and set-url
      for git remotes from the log buffer
- [ ] **Config helper (`:Jconfig`)**: inspect or edit repo/user `jj` config
      (`jj config list` / `jj config edit`)

### From `vim-fugitive`

- [ ] **Split/tab/preview object commands**: `:Jsplit`, `:Jvsplit`, `:Jtabedit`,
      and `:Jpedit` counterparts to `:Jedit`
- [ ] **Buffer-aware file ops (`:JMove`, `:JRename`, `:JDelete`)**: rename or
      delete tracked files while updating/closing open Neovim buffers in place
- [x] **Blob-to-commit & parent navigation**: in `jiejie://` revision buffers,
      jump to the commit (`C`), parent revision (`~`), or status log (`-`)
- [ ] **Hunk-level actions in inline diffs**: visually select or place cursor on
      an inline diff hunk in the log buffer to squash, restore, or split just
      that hunk (without opening an interactive terminal)
- [ ] **Statusline API**: expose `require("jiejie").statusline()` (current short
      change ID, bookmark, conflict/empty/busy indicators) for `lualine` and
      custom statuslines
- [ ] **Smart `:J` / `:Jj` completion**: complete `jj` subcommands, bookmarks,
      tags, workspaces, and revset functions on the Neovim command line

---

## Completed

<details>
<summary>Features, Commands & Configuration</summary>

- [x] Navigation: implement hunk navigation (`[c`, `]c`)
- [x] Statusline: provide winbar integration (file name, diff id, change id)
- [x] Basic feature: Display log in window
- [x] Basic feature: Make `J` / `Jj` a simple wrapper for `jj` CLI
- [x] Basic feature: Display file changes as diff inside the log window
      (parallel async `=` loading via `vim.async`, preserving open diffs across
      log reloads with `commit_id` caching, and `g=` to close all inline diffs)
- [x] Commands: `describe`, `edit`, `squash`, `commit`, `new`, `abandon`,
      `restore`, `revert`, `rebase`, `duplicate`, `bookmark`, `tag`, `advance`,
      `absorb`, `metaedit`, `fix`, `evolog`, `oplog`, `diff`, `Jedit`, `Jblame`
      / `gb`, `:JcLog` / `:JlLog`, `:Jbrowse`, `:Jpr` / `:Jpr checkout` (creating
      and handling PRs), `:Jsign` / `:Junsign`, `:Jupdate` (reloading affected
      visible log buffers), `:J toggle` / `:J!` (toggle log/oplog/evolog
      windows)
- [x] Commands: convenience diff-mode `diffget`/`diffput` mappings
      (`d1o`..`d4o`, `d1p`..`d4p`)
- [x] Commands: new with multiple ancestors (`ci`, `ca`), merge (`cm`, `cM` with
      multiple parents), `cN`, interactive terminal `split` & granular `squash`,
      visual mode support, force (`!`) prefix, `yy`/`yc`/`yC`, `K` preview,
      `o`/`O` splits, workspace management (`gw*` prefix), git push/pull with
      multiple origins
- [x] Log: changed files, jump to file, adjust revision count, toggle views
      (`detached_heads()`, dynamic views), author/description filters,
      `excluded_revset`, shifting commits (`<<`, `>>`), auto-reload on
      file/buffer changes, `!!` force-repeat, `<C-c>` to stop running background
      commands, cryptographic signature status (`🔑`/`⚠️`/`🚫`), customizable
      `format_short_signature(author)` with concealed real email
- [x] Navigation: `(`, `)`, `{`, `}`, `[[`, `]]`, `[m`, `]m`, `[c`, `]c` unified
      across status log, oplog, and evolog
- [x] Configuration: `default_view`, `dynamic_views`, `log_revisions`,
      `excluded_revset`, `browse`, `mappings` (per-buffer and global overrides,
      `<Plug>` bindings)
- [x] Syntax: Lua syntax definitions (`syntax/*.lua`) with distinct MADRC file
      status highlighting and Conventional Commits highlighting (type, scope,
      breaking `!`, `#123` issue refs)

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
- [x] Refactor: follow Lua's style of returning `(nil, err)` / `(false, err)`
      errors across `system.lua`, `jujutsu.lua`, `parsers.lua`, `api.lua`,
      `log.lua`, `commands.lua`, and `log_dirty_check.lua`
- [x] `tests/jiejie_spec.lua`: Add tests for `parse_hunk`, `system.exec`,
      `dirty_clear`, `log_view`, `buf_set_lines`, `reload_or_error`,
      `ignore_immutable`, oplog/evolog navigation, parallel `toggle_diff`, and
      `resolve_mapping_keys`

</details>
