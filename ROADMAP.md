# Roadmap

- [x] Basic feature: Display log in window
- [x] Basic feature: Make J / Jj a simple wrapper for jj CLI
- [x] Commands: describe
- [x] Commands: edit
- [x] Commands: squash
- [x] Commands: commit
- [x] Commands: new
- [x] Log: Display changed files in log view
- [x] Log: Jump to file from log window
- [x] Commands: abandon / restore
- [x] Commands: revert
- [x] Log: Increase / decrease the number of displayed revisions
- [x] Commands: git push & pull
- [x] Basic feature: Display file changes as diff inside the log window
- [x] Commands: op revert (undo) last operation
- [x] Commands: Jedit
- [x] Configuration: expose all key bindings as <Plug>
- [x] Commands: provide convenience mappings for editing the current file in a
      new split (o) or tab (O)
- [x] Commands: squash and commit for individual files
- [x] Navigation: movement mappings for commits, files and hunks
- [x] Commands: rebase
- [x] Commands: bookmark
- [x] Commands: tag
- [x] Commands: duplicate / cherry-pick
- [x] Key: display full summary of a change via K
- [x] Log: support toggling between different log views
- [x] New Feature: Automatically detect changes in files/buffers and reload logs
- [x] Commands: diff
- [x] Commands: add keybindings for rebasing a tree or an individual commit
- [x] Commands: make command keybingings follow jj's aliases; also use uppercase
      keys for deletion or operations on arbitrary change IDs
- [x] Commands: `yy`, `yc` and `yC` for copying the commit description / current
      file name, change ID or commit ID
- [x] Log: add detached_heads() view
- [x] Fix: restore currently doesn't work for commits with multiple ancestors #2
- [x] Commands: track and untrack
- [x] Fix: squash currently doesn't work for commits with multiple ancestors
- [x] Commands: new with multiple ancestors, `ci`, `ca`
- [x] Commands: merge `cm`
- [x] Log: use count to select operation log view, e.g. 3gv instead of g3
- [x] Log: support dynamic views
- [x] Log: `!!` should work like `.` with a leading `!`
- [x] Move view filters into a custom section in the docs
- [x] Log: Add support for shifting / reordering commits back and forth (rebase)
      `<<`, `>>`,
- [x] Log: add more status filters for authors and descriptions
- [x] Bug: highlight mappings in header differently than other data, e.g.
      operation or view data
- [x] Refactor: make jiejie URLs truly unique so that the index and file paths
      can be distinguished
- [x] New feature: operations log support
- [x] Commands: evolog
- [x] Commands: Add jj advance
- [x] Configuration: make default view configurable
- [x] Configuration: make default dynamic views configurable
- [x] Configuration: the number of log entries configurable
- [x] Commands: :JcLog/:JlLog [FILE] for loading the commit history into the
      quickfix/location list see issue #1
- [x] Commands: jj log [FILE] adding a dynamic filter to for the file commit
      history
- [x] Navigation: implement `(, ), {, }, [m, ]m`
- [x] Commands: bookmark track and untrack
- [x] Commands: add cN to ask for a new change ID, allowing multiple inputs
- [x] Commands: split via a terminal and the interactive jj UI (current
      workaround: commit one file instead of the whole change, then squash the
      other files that should be part of the commit)
- [x] Commands: granular squash via a terminal and the interactive jj UI
- [x] Commands: work tree / workspace - not sure what to support here
- [x] Commands: support visual mode for squash, commit, split and restore key
      bindings
- [x] Mappings: rework all keybindings to make them more fugitive / vim like
- [x] Commands: blame / file annotate (`:Jblame`, `:J blame`, `:J annotate`,
      `gb`)
- [x] Commands: absorb (`[!]ca`, `[!]cA`)
- [x] Commands: metaedit --update-author --update-author-timestamp (`[!]cE`)
- [x] Commands: fix (`[!]cf`, `[!]cF`)
- [x] Feature: add support for hiding certain branches from the log view, e.g.
      renovate/
- [x] Commands: support pushing / pulling from different origins
- [x] Commands: :JBrowse to open file in browser see
      <https://github.com/NicolasGB/jj.nvim#browse-current-file-on-remote>
- [x] Navigation: unify navigation across log types: oplog, evolog and status
      log
- [x] Configuration: make mappings configurable

## Priority 1

- [ ] Show conflicts in file names, see https://github.com/jj-vcs/jj/issues/1111
- [ ] Commands: make cM accept multiple inputs (already implemented?)
- [ ] Support file names without leading pipe sign and with a `~` sign:

```
@  oy	†‡commit message⌠⌡∫∬∮∴xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx∵ user@example.com∶∷bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb∼ current working copy∾1
│  M file1.txt
~  M file2.txt
   M file3.txt
```

## Priority 2

- [ ] Docs: make video that show how to use jiejie - which-key for help with key
      bindings
- [ ] Commands: add convencience diffput and diffget mappings, d2p, d2o, ... in
      diff mode
- [ ] Evolog: make evolog work like the status log with `=`, file editing, etc.

## Priority 3

- [ ] Commands: sign, unsign and sign-off commit
- [ ] Log: improve cursor positioning by computing an expected new position,
      e.g. via `search()`
- [ ] Bug: make log reload when `!` commands are executed
- [ ] Commands: something like `Jj toggle` to toggle the visibility of the log
      status window
- [ ] Commands: resolve
- [ ] Mapping: . - make mappings repeatable
- [ ] Commands: prev and next `<p`, `>n` (>> and << already provide similar
      functionality)
- [ ] Commands: sparse
- [ ] Navigation: implement hunk navigation `[c, ]c`
- [ ] Navigation: implement end section navigation `[], ][`
- [ ] Log: Add `cT` mapping to create a merge commit with a tag
- [ ] Log: display conflict status of files (`log --types` .. however this is
      currently incompatible with `--summary`)
- [ ] Log: display signature status
- [ ] Commands: command for making a pull request, see
      <https://github.com/NicolasGB/jj.nvim#open-a-prmr-from-the-log-buffer>
- [ ] Commands: simplify-parents
- [ ] Feature: add support for handling PRs
- [ ] Statusline: provide status line integration, e.g. file name, diff id,
      change id
- [x] Refactor: remove notification from api.lua into log_buffer_mappings
- [ ] Commands: parallelize
- [ ] Log: navigation should open folds
- [ ] Commands: keep open diffs open when reloading the log
- [ ] Commands: add verbose mode for displaying the executed `jj` commands
- [ ] Commands: Jedit directories
- [ ] Refactor: follow lua's style of returning errors
- [ ] Commands: interdiff
- [ ] New Feature: completion for Jj command
- [ ] Commands: :Jgrep for loading the commit history into the quickfix list
- [ ] Commands: :Jcd / Jlcd change directory relative to the repository :cd /
      :lcd

## Code Review & Improvements

### Bugs & Correctness

- [x] `lua/jiejie/system.lua`: Fix tautology
      `if not lopts.error_on_failure or lopts.error_on_failure` in `M.exec` so
      `error_on_failure = false` is respected
- [x] `lua/jiejie/api.lua`: Fix `notify_immutable` returning `false` in both
      branches (currently never aborts operations on immutable changes)
- [x] `lua/jiejie/api.lua`: Remove duplicate `M.CHANGE_STATUS` definition where
      `OperationChangeStatus` overwrites `ChangeStatus`
- [x] `lua/jiejie/api.lua`: Add missing `return` after `callback(nil)` in
      `M.reload` when `nvim_get_current_buf() ~= ctx.buf`
- [x] `lua/jiejie/api.lua`: Fix `M.reload_or_error` falling through to
      reload/success callback when `out.code ~= 0`, `err_continue == false`, and
      `err_notify == false`
- [x] `lua/jiejie/api.lua`: Fix operator precedence and trailing-slash prefix
      matching in `M.workspace_remove`'s `run_on_buf`
- [x] `lua/jiejie/buffer.lua`: Fix swapped `readonly` / `modifiable` restoration
      in `M.buf_set_lines`
- [x] `lua/jiejie/buffer.lua`: Fix `M.focus` passing `M.BUFFER_TYPE.OPLOG`
      instead of `M.BUFFER_TYPE.EVOLOG` to `log_buffer.setup_buffer`
- [x] `lua/jiejie/commands.lua`: Fix `M.Jdiffsplit` referencing non-existent
      `M.SPLIT_DIRECTION` (should be `api.SPLIT_DIRECTION`) and missing
      `change =` key on the first file entry
- [x] `lua/jiejie/commands.lua`: Fix `M.Jlog` reading `file.revision` instead of
      `file.change_id`
- [x] `lua/jiejie/log_dirty_check.lua`: Fix `M.dirty_clear(buf, flag)` using
      `bit.bxor` on `vim.b.jiejie_dirty` instead of
      `bit.band(vim.b[buf].jiejie_dirty or 0, bit.bnot(flag))`
- [x] `lua/jiejie/log_view.lua`: Preserve active `jiejie_log_view` (or
      `M.LOG_DEFAULT_VIEW`) in `M.setup_buffer` instead of unconditionally
      resetting it to `1` on reload
- [x] `lua/jiejie/log.lua`: Use `vim.b[ev.buf]` instead of `vim.b` in
      `BufWritePost` autocmd
- [x] `lua/jiejie/log.lua`: Fire `BufReadPost` after async `load()` completes in
      `load_jiejie_buffer`, and fix invalid `vim.wo[winid][0]` indexing in
      `log.lua` and `api.lua`
- [x] `lua/jiejie/parsers.lua`: Support single-line unified diff hunks with
      omitted `,count` (e.g. `@@ -1 +1,2 @@`) in `M.parse_hunk`
- [x] `lua/jiejie/jujutsu.lua`: Close file descriptors in `create_dummy_editor`
      (`exit()` and `get_edited_file()`) and return `nil` from `M.get_root` when
      `res.code ~= 0` and `err_continue` is true
- [ ] `lua/jiejie/log_buffer_helpers.lua`: Investigate why
      `jj bookmark list -r ::` and `jj bookmark list` return different results
      (`FIXME`)
- [ ] `lua/jiejie/log_buffer_mappings.lua`: Detect untracked local
      bookmarks/tags on remotes for `cbk` / `ctk` instead of limiting to
      `limit_to_change` (`FIXME`)
- [ ] `lua/jiejie/log_buffer.lua`: Guard `vim.wo[winid][0].winbar` with
      `vim.api.nvim_win_is_valid(winid)` inside the async `api.workspace_list`
      callback

### Concurrency, Lifecycle & Resource Management

- [x] `lua/jiejie/context.lua` & `lua/jiejie/system.lua`: Track `BUSY_LOCK` and
      `BUSY_INDICATOR` independently so finishing read-only commands do not
      clear an active workspace lock, and align `sync_busy` with
      `sync_workspace_busy`
- [x] `lua/jiejie/jujutsu.lua`: Remove `describe` from `NOT_BUSY_SUBCMDS` (it
      mutates repository state), remove duplicate `{ "file", "show" }` entry,
      and avoid mutating caller-supplied `opts.args` in `M.cli`
- [x] `lua/jiejie/api.lua`: Cancel the `start_dummy_editor` polling timer when
      `jj` exits early instead of polling for 5s with `vim.uv.os_getpriority`
- [x] `lua/jiejie/timer.lua`: Guard `timer:stop()` / `timer:close()` with
      `not timer:is_closing()` in `clear_interval`
- [x] `lua/jiejie/annotate.lua`: Avoid re-registering buffer keymaps and
      `which-key` groups on reload (`R`), and clean up `src_to_blame` if
      `src_win` closes before `blame_win`

### Performance & Async

- [x] `lua/jiejie/parsers.lua`: Avoid spawning a synchronous `jj workspace root`
      subprocess on every `M.parse_url` call
- [x] `lua/jiejie/log.lua`: Fetch the last operation asynchronously in `M.load`
      instead of running a synchronous `jj operation log` inside `on_exit`
- [x] `lua/jiejie/browse.lua`: Batch or parallelize sequential synchronous `jj`
      CLI calls in `open`, `open_pr`, and `checkout_pr`
- [x] `lua/jiejie/context.lua`: Store contexts in a module-local Lua table
      instead of copying `vim.g.jiejie_contexts` via `vim.tbl_extend` on every
      `get_context`/`set_context`

### Architecture, Refactoring & Error Handling

- [x] `lua/jiejie/jujutsu.lua`: Rename `ignore_immtuable` typo to
      `ignore_immutable`
- [x] `lua/jiejie/api.lua` & `lua/jiejie/buffer.lua`: Pass actual workspace name
      instead of hardcoded `"default"` to `parsers.join_url` (`TODO`)
- [x] `lua/jiejie/log_buffer_helpers.lua`: Verify existence of target change ID
      before passing it on and generate a proper `Change` object (`TODO`)
- [x] `lua/jiejie/oplog_buffer_helpers.lua` &
      `lua/jiejie/evolog_buffer_helpers.lua`: Deduplicate `search_change` with
      `log_buffer_helpers.lua` by parameterizing the line parser
- [ ] `lua/jiejie/log_buffer_mappings.lua`: Split the ~3,000-line file into
      focused mapping modules (navigation, change ops, bookmarks/tags,
      git/workspace) (stray `vim.print()` in `cn` removed)
- [x] `lua/jiejie/parsers.lua`: Return unescaped URLs from `M.join_url` and
      apply `vim.fn.fnameescape` only at Vim command call sites (fixes `bufadd`
      with spaces)
- [x] `lua/jiejie/log.lua`, `oplog.lua`, `evolog.lua`, `api.lua`: Use
      `vim.notify(..., vim.log.levels.ERROR)` instead of `error(...)` inside
      async `vim.schedule_wrap` callbacks
- [x] `lua/jiejie/log_diff.lua`: Scope `jiejie_diff_expansion` to
      `vim.b[ctx.buf]` instead of `vim.b`, and use
      `vim.api.nvim_get_current_tabpage()` directly instead of `math.random` for
      `tabid` (also resolves `FIXME` about `tabnr` instability)
- [ ] `lua/jiejie/log.lua` & `lua/jiejie/log_buffer.lua`: Remove redundant
      `vim.version.ge(vim.version(), "0.13.0-dev")` checks now that Neovim
      0.13+ is required (and document Neovim >= 0.13 in `README.md`)

### Testing

- [x] `tests/jiejie_spec.lua`: Add tests for `parse_hunk` (including single-line
      hunks), `system.exec` `error_on_failure = false`, `dirty_clear`, and
      `log_view` preservation across reloads
- [ ] `tests/jiejie_spec.lua`: Add tests for `notify_immutable` and `Jdiffsplit`
      / `Jlog`
