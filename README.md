# jiejie.nvim

A Neovim plugin for the [Jujutsu](https://github.com/jj-vcs/jj) (`jj`) version
control system, heavily inspired by
[vim-fugitive](https://github.com/tpope/vim-fugitive).

![jiejie](./figures/jiejie.png)

## Features

- **Fugitive-style status log** — interactive log buffer with modified files,
  persistent async inline diffs, split diffs with `diffget`/`diffput` helpers,
  commit previews, quickfix/location-list history, and seamless navigation
  between revision blobs, commits, parent revisions, and the log.
- **Complete Jujutsu operations** — edit, describe, commit, squash, interactive
  terminal split/squash, duplicate/cherry-pick, merge, revert, abandon/restore,
  rebase, absorb, metaedit, fix, sign/unsign, bookmarks, tags, git fetch/push,
  and undo/redo.
- **Built-in conflict resolution** — populate the quickfix/location list with
  conflicts, jump between conflict markers, and resolve them in a 3-way Neovim
  merge view (or fall back to `jj resolve` in a terminal split).
- **File annotations (blame)** — inspect per-line commit history in a
  scrollbound blame split synchronized with your file.
- **Visual mode & register workflows** — select multiple commits or files in
  visual mode to batch-operate on them, or yank change/commit IDs into
  registers to pass directly into duplicate/cherry-pick actions.
- **Multi-workspace & non-blocking concurrency** — add, switch, rename, forget,
  remove, and update workspaces in one session with per-workspace command
  locking, `'busy'` indicators, background command cancellation, and
  repository-scoped auto-reloading.
- **Flexible log views & rich highlighting** — toggle built-in revset views,
  create dynamic filters (by author, description, file, bookmark, tag, or
  revset), or define custom views; includes Conventional Commits highlighting,
  cryptographic signature indicators, and customizable author formatting.
- **Operation & evolution logs** — browse the operation log to restore past
  states and the evolution log to inspect change history, with unified
  navigation across all log buffers.
- **Configurable & session-aware** — remap or disable any keybinding per buffer
  or globally, restore `jiejie://` buffers automatically across `:mksession`
  and `:restart`, and run any `jj` command directly via `:J` / `:Jj`.
- **Forge integration** — open files or commits in your browser and create or
  check out pull/merge requests across GitHub, GitLab, Forgejo, Gitea,
  SourceHut, and Azure DevOps.

## Requirements

- Neovim >= 0.13
- [Jujutsu (`jj`)](https://docs.jj-vcs.dev/latest/install-and-setup/)
- [Git (`git`)](https://git-scm.com/) for checking out pull requests
  (`:Jpr checkout ID`)

## Installation

### [lazy.nvim](https://github.com/folke/lazy.nvim)

```lua
{
  "jceb/jiejie.nvim",
}
```

### `vim.pack`

```lua
vim.pack.add({ "https://github.com/jceb/jiejie.nvim" })
```

## Configuration

Configure via `opts` in `lazy.nvim`, `require("jiejie").setup(opts)`, or
`vim.g.jiejie_config` (for `vim.pack`). See
[lua/jiejie/config.lua](./lua/jiejie/config.lua) for full type annotations.

| Option            | Type                  | Default | Description                                                                                             |
| ----------------- | --------------------- | ------- | ------------------------------------------------------------------------------------------------------- |
| `excluded_revset` | `string`              | `""`    | [Revset](https://docs.jj-vcs.dev/latest/revsets/) excluded from log views and bookmark/tag pickers      |
| `default_view`    | `integer`             | `1`     | Index of the default log view                                                                           |
| `dynamic_views`   | `LogView[]`           | `{}`    | Custom views (`{ revset = "...", description = "...", paths = { ... } }`)                               |
| `log_revisions`   | `integer`               | `10`    | Number of revisions shown by default in the log                                                         |
| `browse`          | `BrowseConfiguration`   | `{}`    | Custom forge hostnames (`hubs`), default `remote`, `pr_remote`, and `pr_branch` for `:Jbrowse` / `:Jpr` |
| `mappings`        | `MappingsConfiguration` | `{}`    | Remap or disable (`false`) keybindings per buffer (`log`, `oplog`, `evolog`, `annotate`, `object`) or globally |

<details>
<summary>Example configuration (lazy.nvim &amp; vim.pack)</summary>

**lazy.nvim:**

```lua
{
  "jceb/jiejie.nvim",
  opts = {
    excluded_revset = 'bookmarks(glob:"renovate/*") | tracked_remote_bookmarks(glob:"renovate/*") | untracked_remote_bookmarks(glob:"renovate/*")',
    default_view = 1,
    dynamic_views = {
      { revset = "merges()" },
    },
    browse = {
      hubs = {
        github = { "github.example.com", "..." },
        gitlab = { "gitlab.example.com", "..." },
        gitea = { "gitea.example.com", "..." },
        forgejo = { "forgejo.example.com", "..." },
        azure = { "azuredevops.example.com", "..." },
        srht = { "srht.example.com", "..." },
      },
    },
    log_revisions = 10,
    mappings = {
      -- Global override across log/oplog/evolog/annotate buffers
      ["q"] = "Q",
      -- Per-buffer overrides (`string`, `string[]`, or `false` to disable)
      log = {
        ["<C-a>"] = { "<C-a>", "+" },
        ["!!"] = false,
      },
      oplog = {},
      evolog = {},
      annotate = {},
    },
  },
}
```

**vim.pack:**

```lua
vim.g.jiejie_config = {
  excluded_revset = 'bookmarks(glob:"renovate/*") | tracked_remote_bookmarks(glob:"renovate/*") | untracked_remote_bookmarks(glob:"renovate/*")',
  default_view = 1,
  dynamic_views = {
    { revset = "merges()" },
  },
  browse = {
    hubs = {
      github = { "github.example.com", "..." },
      gitlab = { "gitlab.example.com", "..." },
      gitea = { "gitea.example.com", "..." },
      forgejo = { "forgejo.example.com", "..." },
      azure = { "azuredevops.example.com", "..." },
      srht = { "srht.example.com", "..." },
    },
  },
  log_revisions = 10,
  mappings = {
    -- Global override across log/oplog/evolog/annotate buffers
    ["q"] = "Q",
    -- Per-buffer overrides (`string`, `string[]`, or `false` to disable)
    log = {
      ["<C-a>"] = { "<C-a>", "+" },
      ["!!"] = false,
    },
    oplog = {},
    evolog = {},
    annotate = {},
  },
}
```

</details>

### Customizing Displayed Author / Email

The status log formats each commit's author via Jujutsu's
`format_short_signature(author)` template alias. To customize how authors or
email addresses are displayed (for example, showing only the local part of the
email address), override `format_short_signature` in your Jujutsu configuration
(`~/.config/jj/config.toml`):

```toml
[template-aliases]
'format_short_signature(signature)' = '''
coalesce(try(signature.email().local(), ""), email_placeholder)
'''
```

## Commands

| Command                    | Description                                                                                                                |
| -------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `:J` / `:Jj` / `:JJ`       | Open or focus the status log buffer (`!` toggles visibility)                                                               |
| `:J toggle [log\|oplog\|evolog]` | Toggle visibility of the status log, operation log, or evolution log window                                         |
| `:J [args]`                | Run any `jj` CLI command (`:J!` adds `--ignore-immutable`)                                                                 |
| `:J log [file...]`         | Open status log, optionally filtered to specific file(s)                                                                   |
| `:J oplog`                 | Open the operation log buffer                                                                                              |
| `:J evolog [rev]`          | Open the evolution log buffer (defaults to `@`)                                                                            |
| `:Jedit [object]`          | Edit a file at a given revision (e.g. `:Jedit @-:%`)                                                                       |
| `:Jread [object]`          | Replace the current buffer (or range) with a file at a given revision (defaults to `@-`)                                   |
| `:Jdiffsplit [object]`     | Diff current file against revision or direct ancestors (`:Jvdiffsplit` / `:Jhdiffsplit` for vertical/horizontal)           |
| `:JcLog [file]`            | Load change history into the quickfix list (`:0JcLog` for current file)                                                    |
| `:JlLog [file]`            | Load change history into the location list (`:0JlLog` for current file)                                                    |
| `:Jblame [rev]`            | Show `jj file annotate` in a scrollbound left split (also `:J blame` / `:J annotate`)                                      |
| `:[range]Jbrowse[!] [obj]` | Open file, object, or commit in browser (`!` copies URL; supports GitHub, GitLab, Gitea, Forgejo, Azure DevOps, SourceHut) |
| `:Jpr[!] [subcmd] [...]`   | Open new PR in browser (`!` copies URL) or checkout existing PR by ID (`:Jpr checkout <id> [remote]`, `!` uses `jj edit`)  |
| `:Jsign[!] [rev...]`       | Cryptographically sign revision(s) (`!` adds `--ignore-immutable`; defaults to `@` or change under cursor in log)          |
| `:Junsign[!] [rev...]`     | Drop cryptographic signature from revision(s) (`!` adds `--ignore-immutable`; defaults to `@` or change under cursor)      |
| `:Jconflicts[!] [rev]`     | List conflicted files into quickfix (`:Jlconflicts` for location list; `!` only populates without opening/jumping)         |
| `:Jresolve[!] [file]`      | Open 3-way merge view (`ours \| merge \| theirs`, with `d1o`/`d3o` & `[x`/`]x`; `!` runs `jj resolve` in terminal)        |
| `:Jupdate`                 | Update stale workspace                                                                                                     |

## Keybindings

### Conventions

- **`@` is the center** — operations like rebase, squash, merge, and duplicate
  act on the current change (`@`).
- **Cursor is the target** — placing the cursor on another change targets that
  change (e.g. rebasing `@` onto it).
- **`!` prefix forces** — prepend `!` to ignore immutability
  (`--ignore-immutable`), move bookmarks backwards (`--allow-backwards`),
  overwrite on rename, or track an untracked file.
- **Uppercase prompts** — uppercase variants prompt for an arbitrary target
  (e.g. `cbM` moves any bookmark here, while `cbm` picks from the current
  branch).
- **Jujutsu mnemonics** — prefixes mirror `jj` aliases (e.g. `c` for change,
  `cb` for bookmark, `ct` for tag, `r` for rebase, `s` for views/splits, `g` for
  git/workspaces).
- **Visual mode & registers** — select multiple commits or files in visual mode
  (`V` / `v`) to batch-operate on them. Yank multiple change/commit IDs into a
  named register (e.g. `"ayc`) and pass that register to duplicate/cherry-pick
  mappings (e.g. `"app`, `"apb`, `"apP`).
- **Safe concurrency** — only one `jj` command runs at a time per workspace
  (tracked via Neovim's `'busy'` buffer option); parallel commands in the same
  workspace are ignored with a warning while other workspaces remain responsive.

Only primary keybindings are listed below (aliases are omitted for brevity).
Press `g?` in any jiejie buffer or run `:help jiejie` for the complete
reference.

### Navigation & Window

| Key                | Action                                                  |
| ------------------ | ------------------------------------------------------- |
| `<CR>`             | Edit change or file                                     |
| `o` / `gO` / `O`   | Open file in split / vertical split / tab               |
| `K`                | Preview change                                          |
| `<Tab>`            | Next file or hunk (auto-expands inline diff)            |
| `(` / `)`          | Prev / next change or file                              |
| `{` / `}`          | Prev / next change                                      |
| `[m` / `]m`        | Prev / next file                                        |
| `[c` / `]c`        | Prev / next inline diff hunk                            |
| `[[` / `]]`        | Prev / next section                                     |
| `<C-a>` / `<C-x>`  | Show more / fewer revisions                             |
| `<C-c>`            | Stop any running background `jj` command                |
| `R`                | Reload log                                              |
| `U`                | Update stale working copy                               |
| `q` / `gq`         | Close log window / close preview                        |
| `.` / `!!`         | Pre-populate `:` or `:!` command with file              |
| `yy` / `yc` / `yC` | Copy commit message or filename / change ID / commit ID |
| `g?`               | Show help                                               |

### Diffs

| Key         | Action                                |
| ----------- | ------------------------------------- |
| `=`         | Toggle inline diff                    |
| `g=`        | Close all open inline diffs           |
| `da`        | Annotate (blame) file under cursor    |
| `dd` / `dD` | Diff file vs `@` / vs ancestors       |
| `dv` / `dV` | Vertical diff vs `@` / vs ancestors   |
| `dh` / `dH` | Horizontal diff vs `@` / vs ancestors |
| `dq`        | Close diff                            |
| `[!]dr`     | Resolve conflict in 3-way merge view (`!`: terminal `jj resolve`) |
| `[!]dR`     | List conflicts in quickfix (`!`: populate without opening file)   |
| `d?`        | Diff help                             |

### Changes & Commits

| Key                       | Action                                                         |
| ------------------------- | -------------------------------------------------------------- |
| `cc`                      | Commit change or file                                          |
| `ca` / `cA`               | Absorb change or file / into selected change(s)                |
| `ce` / `cd`               | Edit description / edit first line                             |
| `cE`                      | Update author & timestamp (`metaedit`)                         |
| `cf` / `cF`               | Fix change(s) / all lines                                      |
| `a` / `A`                 | Append change after cursor (`A`: `--no-edit`)                  |
| `i` / `I`                 | Insert change before cursor (`I`: `--no-edit`)                 |
| `cn` `cN`                 | New branch after change / changes                              |
| `cm` / `cM` / `crB`       | Merge `@` with change / any change / any bookmark              |
| `cs` / `cS` / `ci` / `cI` | Squash (interactively) into parent or change / into any change |
| `S` / `gS`                | Split change or file interactively / onto any change           |
| `pp` / `pP`               | Duplicate `@` onto change / onto any change                    |
| `pb` / `pB` / `pt`        | Duplicate `@` onto branch bookmark / any bookmark / any tag    |
| `cR`                      | Revert change                                                  |
| `X`                       | Abandon change or restore file                                 |
| `x`                       | Untrack file (`!x` to track)                                   |
| `u` / `<C-r>`             | Undo / redo operation                                          |
| `c<Space>` / `s<Space>`   | Pre-populate `:Jj commit` / `:Jj squash`                       |
| `c?`                      | Commit help                                                    |

### Rebasing

| Key                                         | Action                                                                        |
| ------------------------------------------- | ----------------------------------------------------------------------------- |
| `<<` / `>>`                                 | Shift `@` after / before change                                               |
| `rr` / `rR`                                 | Rebase `@`+branch onto change / any change                                    |
| `rs` / `rS`                                 | Rebase `@`+descendants onto change / any change                               |
| `ro` / `rO`                                 | Rebase `@` onto change / any change                                           |
| `rtb` / `rts` / `rto`                       | Rebase `@`+branch / `@`+descendants / `@` onto `trunk()`                      |
| `rbb` / `rbB`, `rbs` / `rbS`, `rbo` / `rbO` | Rebase `@`+branch / `@`+descendants / `@` onto branch bookmark / any bookmark |
| `rTb` / `rTs` / `rTo`                       | Rebase `@`+branch / `@`+descendants / `@` onto any tag                        |
| `r<Space>`                                  | Pre-populate `:Jj rebase`                                                     |
| `r?`                                        | Rebase help                                                                   |

### Bookmarks & Tags

| Key                   | Action                                               |
| --------------------- | ---------------------------------------------------- |
| `cbc` / `cba`         | Create bookmark / advance closest bookmark here      |
| `cbm` / `cbM` / `cbt` | Move branch bookmark / any bookmark / `trunk()` here |
| `cbr` / `cbR`         | Rename bookmark here / any bookmark                  |
| `cbk` / `cbK` / `cbu` | Track local / remote / untrack bookmark              |
| `ctk` / `ctK` / `ctu` | Track local / remote / untrack tag                   |
| `cbf` / `cbF`         | Forget bookmark here / any bookmark (locally)        |
| `cbx` / `cbX`         | Delete bookmark here / any bookmark (incl. remote)   |
| `ctc` / `ctm`         | Create tag / move any tag here                       |
| `ctx` / `ctX`         | Delete tag here / any tag                            |

### Workspaces

| Key   | Action                                   |
| ----- | ---------------------------------------- |
| `gwa` | Add workspace after change               |
| `gws` | Switch to another workspace's log buffer |
| `gwR` | Rename current workspace                 |
| `gwF` | Forget workspace (keeps files on disk)   |
| `gwX` | Remove workspace                         |

### Git

| Key           | Action                                                   |
| ------------- | -------------------------------------------------------- |
| `gu`          | Git fetch all remotes                                    |
| `gp` / `gP`   | Git push / push to specific remote                       |
| `gsa` / `gsA` | Git push all bookmarks / to specific remote              |
| `gsb` / `gsB` | Git push bookmark here / any bookmark to specific remote |
| `gst` / `gsT` | Git push tags / to specific remote                       |
| `grl`         | List git remotes (select to copy URL)                    |
| `gra`         | Add git remote                                           |
| `grR`         | Rename git remote                                        |
| `grX`         | Remove git remote                                        |
| `gru`         | Set / update git remote URL                              |
| `ghb`         | Open change or file under cursor in browser (`:Jbrowse`) |
| `gho`         | Open new PR in browser for change under cursor (`:Jpr`)  |
| `ghc`         | Prompt for PR ID and check it out (`:Jpr checkout`)      |

### Views, Filters & Logs

| Key                       | Action                                           |
| ------------------------- | ------------------------------------------------ |
| `[count]ss` / `[count]sq` | Switch log view / close dynamic view             |
| `sa` / `sA`               | Filter by author here / prompt for author        |
| `sb` / `sB`               | View bookmark + direct children / + all children |
| `sd`                      | Filter by description                            |
| `sf`                      | Filter by change or file                         |
| `sr`                      | Filter by revset                                 |
| `st` / `sT`               | View tag + direct children / + all children      |
| `so` / `sO`               | Open operation log (horizontal / vertical)       |
| `se` / `sE`               | Open evolution log (horizontal / vertical)       |
| `s?`                      | View/filter help                                 |

### Visual Mode

In the status log buffer, visual selections (`v` / `V`) work on:

| Mappings                                            | Visual selection behavior                                                       |
| --------------------------------------------------- | ------------------------------------------------------------------------------- |
| `yy` / `yc` / `yC`                                  | Copy multiple filenames or descriptions / change IDs / commit IDs               |
| `pp`, `pP`, `pb`, `pB`, `pt`                        | Duplicate all selected commits onto `@` (`pp`) or the chosen target             |
| `X`                                                 | Abandon selected commits (confirms if >1) or restore selected files in 1 commit |
| `x`                                                 | Untrack (`!x`: track) all selected files in `@`                                 |
| `cc`                                                | Commit all selected files from `@`                                              |
| `ca`, `cA`                                          | Absorb selected files from 1 commit, or (`cA`) absorb `@` into selected commits |
| `cs`, `cS`, `ci`, `cI`, `S`, `gS`                   | Squash or interactively split selected files within a single commit             |
| `cR` / `cm` / `cE` / `cf` / `cF`                    | Revert / merge / `metaedit` / `fix` for selected commits                        |
| `<<` / `>>`                                         | Shift all selected commits up / down                                            |
| `rr` / `rR`, `rs` / `rS`, `ro` / `rO`, `rb*`, `rt*` | Rebase all selected commits onto `@` or the chosen target                       |
| `=` / `sf`                                          | Toggle inline diffs / create dynamic view for all selected files or changes     |
| `.` / `!!`                                          | Pre-populate `:` or `:!` with all selected file paths                           |

### Operation Log (`:J oplog`) & Evolution Log (`:J evolog`)

| Key               | Operation Log                           | Evolution Log                           |
| ----------------- | --------------------------------------- | --------------------------------------- |
| `<CR>`            | Restore operation                       | Edit change                             |
| `K`               | Preview operation                       | Preview change                          |
| `so` / `sO`       | Open status log (horizontal / vertical) | —                                       |
| `se` / `sE`       | —                                       | Open status log (horizontal / vertical) |
| `R`               | Reload oplog                            | Reload evolog                           |
| `<C-a>` / `<C-x>` | Show more / fewer revisions             | Show more / fewer revisions             |
| `<C-c>`           | Stop running background `jj` command    | Stop running background `jj` command    |
| `q`               | Close oplog window                      | Close evolog window                     |
| `g?`              | Show help                               | Show help                               |

### Revision & Commit Buffers (`jiejie://`)

| Key         | Revision Blob (`:Jedit`)             | Commit View (`K`)                     |
| ----------- | ------------------------------------ | ------------------------------------- |
| `C`         | Open commit view for this revision   | Open status log                       |
| `[count]~`  | Open parent revision of this file    | Open parent commit                    |
| `<CR>`      | —                                    | Open file under cursor (at hunk line) |
| `[m` / `]m` | —                                    | Prev / next file (`diff --git`)       |
| `[c` / `]c` | —                                    | Prev / next diff hunk                 |

## Limitations

- Changing the commit log or operation log
  [node icon style](https://docs.jj-vcs.dev/latest/config/#node-style) will
  break the plugin.
- `jj` does not yet support pushing tags directly (see
  <https://github.com/jj-vcs/jj/issues/7908#issuecomment-3585357172>). Use `grt`
  / `grT` or run `git push --tags` manually.

## Roadmap

See [ROADMAP.md](./ROADMAP.md).

## References

- [Jujutsu documentation](https://docs.jj-vcs.dev/latest/)
- [Jujutsu Wiki — Vim & Neovim integration](https://github.com/jj-vcs/jj/wiki/Vim,-Neovim)
- [Jujutsu Tutorial by Steve Klabnik](https://steveklabnik.github.io/jujutsu-tutorial/)
- [Jujutsu for Everyone](https://jj-for-everyone.github.io/)
- Introductions & talks:
  - [Git Merge 2024 intro](https://www.youtube.com/watch?app=desktop&v=LV0JzI8IcCY)
    by Martin von Zweigbergk
  - GitButler's [intro](https://www.youtube.com/watch?app=desktop&v=dwyMlLYIrPk)
    and [advanced](https://www.youtube.com/watch?v=PsiXflgIC8Q) videos
  - [More media](https://github.com/jj-vcs/jj/wiki/Media)
- Articles:
  - [Git Is Not Fine by Bridget Phillips](https://www.billjings.com/posts/title/git-is-not-fine/)
  - [Jujutsu megamerges for fun and profit](https://isaaccorbrey.com/notes/jujutsu-megamerges-for-fun-and-profit)
