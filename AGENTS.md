# AGENTS.md

## Project Overview

`jiejie.nvim` is a Neovim plugin for the
[Jujutsu (`jj`)](https://github.com/jj-vcs/jj) version control system, inspired
by `vim-fugitive`. It is written in Lua with Vim syntax definitions and Vim help
documentation.

## Commands

Defined in `Justfile`:

- **Run tests**:
  ```sh
  just test
  # Equivalent to:
  nvim --headless -c "Lazy load plenary.nvim | PlenaryBustedDirectory tests/ {minimal_init = 'tests/jiejie_spec.lua'}"
  ```
- **Watch tests** (requires Nushell `nu` and `just`):
  ```sh
  just dev-test
  ```
- **Format code**:
  ```sh
  just format
  ```

Lua formatting is configured in `.stylua.toml` (StyLua: 2-space indent,
160-column width, Unix line endings, `AutoPreferDouble` quotes, `Always` call
parentheses).

## Repository Structure

- `plugin/jiejie.lua` — Auto-setup entry point (`vim.g.jiejie_config`).
- `lua/jiejie.lua` — Plugin `setup(opts)` initializing `log_view`, `context`,
  and `commands`.
- `lua/jiejie/` — Core Lua modules:
  - `config.lua` — User configuration schema (`Configuration`) and defaults.
  - `commands.lua` — User commands (`:J`, `:Jj`, `:JJ`, `:Jedit`, `:Jdiffsplit`,
    `:Jvdiffsplit`, `:Jhdiffsplit`, `:JcLog`, `:JlLog`, `:Jblame`, `:Jupdate`)
    and `jiejie://` buffer/session handling.
  - `context.lua` — Workspace context resolution and per-workspace busy locking
    (`'busy'` buffer option).
  - `system.lua` — Process execution via `vim.system` (`M.exec`) and interactive
    terminal splits via `vim.fn.jobstart` (`M.term`).
  - `jujutsu.lua` — `jj` CLI wrapper, argument helpers (`--ignore-immutable`,
    `--allow-backwards`), and read-only subcommand allowlist
    (`NOT_BUSY_SUBCMDS`).
  - `api.lua` — High-level Jujutsu operations (describe, commit, squash, split,
    duplicate, merge, revert, abandon, restore, rebase, bookmarks, tags,
    workspaces, diffs, git fetch/push).
  - `parsers.lua` — Parsers for `jj` log/evolog/oplog output, `jiejie://` URLs,
    diff hunks, objects, filenames, bookmarks/tags, workspaces, and annotate
    lines.
  - `buffer.lua` — Buffer rendering, header creation, and focus management
    (`BUFFER_TYPE.LOG`, `OPLOG`, `EVOLOG`).
  - `log.lua`, `oplog.lua`, `evolog.lua` — Custom `jj` templates and async
    buffer loaders.
  - `log_buffer.lua`, `log_buffer_helpers.lua`, `log_buffer_mappings.lua` —
    Status log buffer setup, helpers, and keymaps.
  - `oplog_buffer_helpers.lua`, `oplog_buffer_mappings.lua` — Operation log
    helpers and keymaps.
  - `evolog_buffer_helpers.lua`, `evolog_buffer_mappings.lua` — Evolution log
    helpers and keymaps.
  - `log_view.lua` — Built-in and user-configured (`dynamic_views`) revset
    views.
  - `log_diff.lua` — Inline diff toggling inside log buffers.
  - `log_dirty_check.lua` — Repository-scoped dirty flags (`DIRTY_CONTENT`,
    `DIRTY_CURSOR`, `DIRTY_WORKSPACE`) and auto-reload.
  - `annotate.lua` — `jj file annotate` scrollbound split view.
  - `timer.lua` — Timer utilities.
- `syntax/` — Vim syntax highlighting (`jiejie.vim`, `jiejie_annotate.vim`,
  `jiejie_change.vim`, `jiejie_evolog.vim`, `jiejie_opchange.vim`,
  `jiejie_oplog.vim`).
- `doc/` — Vim help files (`jiejie.txt`, `jiejie_evolog.txt`,
  `jiejie_oplog.txt`).
- `tests/` — Plenary busted test suite (`tests/jiejie_spec.lua`).

## Conventions & Architecture Notes

- **LuaLS Type Annotations**: Modules use LuaLS doc comments (`--- @class`,
  `--- @field`, `--- @param`, `--- @return`, `--- @type`, `--- @enum`). Keep
  annotations accurate when modifying function signatures or data structures.
- **Formatting**: Match `.stylua.toml` (2 spaces, max 160 chars, double quotes,
  parentheses on all calls).
- **Per-Workspace Concurrency**: Commands are scoped by workspace root
  (`ctx.root`). Mutating commands acquire a per-workspace lock via
  `context.set_busy` / `system.exec(..., { set_busy_lock = true })`; read-only
  commands listed in `NOT_BUSY_SUBCMDS` in `lua/jiejie/jujutsu.lua` only set the
  busy indicator without locking.
- **Templates & Parsers**: `log.lua`, `oplog.lua`, and `evolog.lua` use custom
  Unicode-delimited `jj` templates paired with `lua/jiejie/parsers.lua`. Any
  change to a template must be mirrored in `parsers.lua` and covered by unit
  tests in `tests/jiejie_spec.lua`.
- **Documentation & Roadmap**:
  - When adding or changing commands, configuration options, or keybindings,
    update the corresponding Vim help files in `doc/` and `README.md`.
  - Always update `README.md` for every larger change (features, workflows,
    requirements, configuration, or notable behavior).
  - Always record an entry in `ROADMAP.md` for larger changes. If an entry
    already exists in `ROADMAP.md`, do not delete it upon completion—mark it
    completed (`- [x]`), update its description if needed, and move it under
    `## Completed`.
- **Commit Messages**: After each command that modifies the repository's
  contents, include a brief suggested commit message (e.g. Conventional Commits
  format) in the response.
