# Jujutsu (`jj`) Neovim Frontends Comparison

A side-by-side comparison of five full VCS frontends for [Jujutsu (`jj`)](https://github.com/jj-vcs/jj) in Neovim:

1. **[jiejie.nvim](https://github.com/jceb/jiejie.nvim)** — `vim-fugitive`-inspired single status log hub
2. **[jj.nvim](https://github.com/NicolasGB/jj.nvim)** — modular log/status hub with interactive modes, pickers, and pluggable diff backends
3. **[neojj](https://github.com/NicholasZolton/neojj)** — Magit-inspired Jujutsu interface forked from Neogit
4. **[yannvanhalewyn/jujutsu.nvim](https://github.com/yannvanhalewyn/jujutsu.nvim)** — lightweight, LazyGit-inspired interactive log with fast UX
5. **[dont-be-evil-company/jujutsu.nvim](https://github.com/dont-be-evil-company/jujutsu.nvim)** — Magit-style Neogit-inspired rewrite with zero required deps and a full forge/PR review suite

> **Snapshot date:** December 2026 (based on each repository's `main` branch, README/docs, and GitHub metadata).

---

## At a Glance

| Attribute | `jiejie.nvim` | `jj.nvim` | `neojj` | `yann/jujutsu.nvim` | `dbe/jujutsu.nvim` |
| --- | --- | --- | --- | --- | --- |
| **Repository** | [jceb/jiejie.nvim](https://github.com/jceb/jiejie.nvim) | [NicolasGB/jj.nvim](https://github.com/NicolasGB/jj.nvim) | [NicholasZolton/neojj](https://github.com/NicholasZolton/neojj) | [yannvanhalewyn/jujutsu.nvim](https://github.com/yannvanhalewyn/jujutsu.nvim) | [dont-be-evil-company/jujutsu.nvim](https://github.com/dont-be-evil-company/jujutsu.nvim) |
| **License** | MIT | MIT | MIT | MIT | MIT |
| **Neovim Req.** | **>= 0.13** | **>= 0.11** | **>= 0.10** | **>= 0.10** | **>= 0.12** |
| **jj Version Req.** | `jj` (any recent) | `jj` (any recent) | **`jj >= 0.35`** (CI: 0.42) | `jj` (any recent) | `jj` (any recent) |
| **Required Deps** | None | None | **`plenary.nvim`** | None | None |
| **Optional Deps** | `git` (for `:Jpr checkout`) | `snacks.nvim`, `diffview.nvim`, `codediff.nvim`, `gh`, `git` | `diffview.nvim`, `codediff.nvim`, `telescope`, `fzf-lua`, `mini.pick`, `snacks.nvim`, `git` | `difftastic.nvim` (default preset), `diffview.nvim`, `codediff.nvim` | `diffview.nvim`, `codediff.nvim`, `telescope`, `fzf-lua`, `snacks.nvim`, `mini.pick`, `gh`/`glab` |
| **Latest Release** | None (`main`) | `v0.9.0` (pre-v1) | **`v1.11.0`** (SemVer) | None (`main`, early dev) | **`v2.3.0`** |
| **Stars / Forks / Issues** | 95 / 2 / 0 | 285 / 42 / 6 | 73 / 4 / 2 | 57 / 3 / 1 | 30 / 0 / 0 |
| **Created / Last Pushed** | 2026-01-06 / 2026-12-19 | 2025-06-24 / 2026-12-18 | 2026-03-07 / 2026-12-12 | 2026-01-04 / 2026-12-19 | 2026-07-15 / 2026-10-20 |
| **Lua Files / Lines** | 35 / ~12,530 | 25 / ~11,271 | 106 / ~22,442 | **11 / ~3,763** | 118 / ~27,407 |
| **Entry Point** | `:J` / `:Jj` / `:JJ` (auto-setup) | `:J` + Lua API (`setup()` required) | `:Neojj` + Lua API | `:JJ` + Lua API (auto-setup) | **Lua API only** (`require("jujutsu").open()`) |
| **UI Inspiration** | `vim-fugitive` | Custom modular + modes | Magit / Neogit (fork) | LazyGit | Magit / Neogit (rewrite) |

---

## Feature Comparison Matrix

| Feature | `jiejie.nvim` | `jj.nvim` | `neojj` | `yann/jujutsu.nvim` | `dbe/jujutsu.nvim` |
| --- | --- | --- | --- | --- | --- |
| **Primary Hub** | Single interactive status log buffer | Log buffer + separate status buffer | Magit-style status buffer + popups | Single interactive log buffer | Magit-style status buffer + popups |
| **Inline Diffs / Files in Hub** | **Persistent async inline diffs** (`=`, `commit_id` cache) | Summary tooltip (`<S-k>`) | Expandable inline file diffs (`<Tab>`) | Expandable changed file list (`<Tab>`) | Expandable inline file diffs (`<Tab>`) |
| **Hunk / Chunk Actions** | Hunk navigation (`[c`/`]c`); split/squash via terminal | Via floating terminal `jj split` / `squash -i` | **Direct chunk commands** (`x`/`S`/`C`/`gs` on diff hunks/lines) | On roadmap (`hunk.nvim` planned) | Visual hunk split via popup (`P`→`f`) |
| **Built-in Diff Viewer** | Split diffs + `d1o`–`d4o`/`d1p`–`d4p` helpers | Native floating `jj show`/`diff` + split diffs | Inline diffs (+ word-diff & optional treesitter) | None built-in (delegates to presets) | **Built-in side-by-side DiffView** + file panel |
| **External Diff Backends** | None | `diffview`, `codediff` *(colocated)* | `diffview`, `codediff` *(colocated)* | **`difftastic`** *(default)*, `diffview`, `codediff` | `diffview`, `codediff` |
| **Conflict Resolution** | **Built-in 3-way merge view** (`:Jresolve`), quickfix (`:Jconflicts`), `!` terminal fallback | Floating terminal `jj resolve` + **`resolve_strategies`** (incl. external GUI/non-interactive) + pickers | Status/popup conflict workflow | On roadmap (`jj-diffconflicts` planned) | **3-pane checkbox merge editor** (Incoming / Current / Result) |
| **Blame / Annotate** | Scrollbound split (`:Jblame`) | Scrollbound split (`:J annotate`) + **line tooltip** (`:J annotate_line`) | Not highlighted in README | Not listed | `jj file annotate` + **file history panel** |
| **Gutter Signs (`gitsigns`-style)** | No (use `vcsigns.nvim`) | No (use `vcsigns.nvim`) | No (use `vcsigns.nvim`) | No (use `vcsigns.nvim`) | **Built-in `jjsigns`** |
| **Statusline / Lualine** | Winbar integration; statusline API on roadmap | No | No | No | **Built-in `lualine` module** (`+`/`~`/`-`, change ID, bookmark) |
| **Revision File Buffers** | `jiejie://` (`:Jedit`, `:Jread`, parent `~`, commit `C`, **session restore**) | `jj://` (`:Jedit`/`read`/`tabedit`/`split`/`vsplit`; **writable** via `jj diffedit`) | Not highlighted | `gf`/`gF`/`O` open file at revision or working copy | Open files from status/diff/review |
| **Multi-select / Batch Ops** | Visual mode (`V`/`v`) + **register workflows** (`"ayc` → `"app`) | Visual mode (`V`) for diff, history, new, abandon, rebase/squash/duplicate modes | Visual mode on diff chunks | Toggle selection (`m` / `c`) for diff, new/megamerge, abandon, rebase, squash, push | Visual mode on hunks for split |
| **Core `jj` Ops** | Complete (edit, desc, commit, squash, split, dup, merge, rebase, abandon, undo/redo) | Complete (core set) | Complete (via popups) | Core set (desc, new, abandon, absorb, edit, squash, rebase, undo) | Complete (via popups) |
| **Advanced `jj` Ops** | **`absorb`, `metaedit`, `fix`, `revert`, `sign`/`unsign`, `untrack`/`track`, `advance`** | Passthrough via `:J <args>` | Undo popup, sequencer, etc. | `absorb`, global flags menu (`G`), revset (`l`) | Stat view (`S`), change history (`dc`), range/trunk diff (`dr`/`dt`) |
| **`oplog` / `evolog`** | **Both dedicated** (`:J oplog`, `:J evolog`) | Passthrough only | `reflog_view` / undo popup | Roadmap (`U` for op log) | Undo popup |
| **Workspaces** | **Full** (`gw*`: add, switch, rename, forget, remove, update) | Passthrough only | **Full** (`workspace` popup + quick-add worktrees + init/open hooks) | Not listed | **`workspace` popup** (`w`) |
| **Bookmarks & Tags** | Full (bookmarks + tags) | Full (bookmarks + tags; tag push via `git` in colocated) | Full (bookmarks + tags; tag push requires `git` + colocated) | Bookmarks (`b`/`B`, push/pull/fetch) | Bookmarks (`b`/`F`) |
| **Git Remotes** | Full CRUD (`gr*`: list, add, rename, remove, set-url, fetch, push) | Fetch & push (passthrough for remote CRUD) | Fetch & push | Fetch, pull, push (`f`/`F`/`p`/`P`) | `remote` (`m`), `fetch` (`f`), `push` (`p`) popups |
| **Forge / PR / Issue Suite** | `:Jbrowse` & `:Jpr` (GitHub, GitLab, Gitea, Forgejo, **SourceHut**, **Azure DevOps**) + `:Jpr checkout` | `:Jbrowse`, `:J open_pr` (GitHub, GitLab, Gitea, Forgejo), `:J fetch_pr` (`gh`) | PR annotation & `o` open (`gh` / extra hosts) | Not listed | **Full forge hub**: PR/MR inline code review, issue/PR conversation panel, CI runs, workflows (GitHub, GitLab, **Bitbucket**, Forgejo/Codeberg) |
| **Fuzzy Pickers** | Built-in prompts / quickfix / loclist | `snacks.nvim` or `vim.ui.select` | `telescope`, `fzf-lua`, `mini.pick`, `snacks.nvim` | Built-in prompts | **Built-in fuzzy finder** + `telescope`, `fzf-lua`, `snacks`, `mini.pick` |
| **Auto-refresh / Filewatcher** | Repo-scoped auto-reload + per-workspace lock & `'busy'` | Refresh after plugin actions | **`.jj/` filewatcher** | Refresh (`R`) and after actions | `.jj/` watcher for `jjsigns` + manual `<C-r>` |
| **Passthrough CLI** | `:J` / `:Jj` / `:JJ` (`!` adds `--ignore-immutable`) | `:J <args>` (read-only terminal buffer, honors `ui.default-command`) | Via popup/console | `:JJ <command>` | Lua API only (no user commands) |
| **Syntax Highlighting** | MADRC, **Conventional Commits**, crypto sig icons (`🔑`/`⚠️`/`🚫`) | Terminal/jj output + mode highlights | Word-diff + optional **treesitter diff highlight** | Log syntax highlighting | Markdown treesitter in review/issue panels + forge label colors |
| **Documentation** | README, ROADMAP, Vim help, `g?` | **VitePress site with video demos**, Vim help, `g?` | README + `CHANGELOG.md` + `docs/` | README with demo videos + `?` | README + GitHub Wiki screenshots + `CHANGELOG.md` |

---

## Philosophy & Profile of Each Plugin

### 1. `jceb/jiejie.nvim` — *The `vim-fugitive` for Jujutsu*
- **Strengths:** Completely self-contained (zero optional plugins); persistent async inline diffs in the log; built-in 3-way merge view (`:Jresolve`); broadest native `jj` command coverage (`oplog`, `evolog`, workspaces, `absorb`, `metaedit`, `fix`, `revert`, `sign`/`unsign`, remote CRUD); visual-mode batch ops and register workflows (`"ayc` → `"app`); Conventional Commits highlighting; session restoration for `jiejie://` buffers; per-workspace locking with `'busy'` indicator and `<C-c>` cancellation; supports SourceHut & Azure DevOps.
- **Trade-offs:** Requires **Neovim >= 0.13**; no tagged releases yet; no external diff viewer or picker integrations; customizing `jj` node icon style breaks parsing; dense chord-based keybindings to learn.

### 2. `NicolasGB/jj.nvim` — *Modular, Approachable, Well-Documented*
- **Strengths:** Most starred (285★) with the best documentation ([jj.nicolasgb.com](https://jj.nicolasgb.com) with video demos) and a clearly documented public Lua API; **stateful interactive modes** for rebase/squash/duplicate with highlighted source and destination; **writable `jj://` buffers** (`:w` rewrites mutable revisions via `jj diffedit`); pluggable diff backends (`native`, `diffview`, `codediff`) with history diffs; configurable `resolve_strategies`; `snacks.nvim` pickers with `vim.ui.select` fallback; `annotate_line` tooltip; supports Neovim 0.11+.
- **Trade-offs:** Pre-v1 (`v0.9.0`, breaking changes possible); `diffview`/`codediff`, `tag push`, and `fetch_pr` require colocated Git repos; no dedicated `oplog`, `evolog`, or workspace buffers yet; Telescope picker still planned.

### 3. `NicholasZolton/neojj` — *Magit/Neogit Experience for `jj`*
- **Strengths:** Hard fork of **Neogit**, so muscle memory from Neogit/Magit transfers directly; follows **SemVer** (`v1.11.0`); supports Neovim >= 0.10; standout **transactional chunk commands** (`x` discard, `S` split, `C` commit, `gs` squash directly on inline diff hunks/lines); **`.jj/` filewatcher** for live updates; word-diff and optional treesitter highlighting inside diff hunks; widest picker support (`telescope`, `fzf-lua`, `mini.pick`, `snacks.nvim`); strong workspace popup with quick-add worktrees and init/open hooks; `gh` PR annotations.
- **Trade-offs:** Requires **`plenary.nvim`** and **`jj >= 0.35`**; large codebase (~22.4k LOC / 106 files); `diffview`, `codediff`, and tag pushes require colocated Git repos (work underway to remove this for diffs); no `jjsigns` or full PR review UI.

### 4. `yannvanhalewyn/jujutsu.nvim` — *Minimal, Fast, LazyGit-Style Log*
- **Strengths:** By far the **smallest and simplest codebase** (~3.8k LOC / 11 files); supports Neovim >= 0.10; built around **`difftastic.nvim`** (default preset), `diffview.nvim`, and `codediff.nvim` with live preset switching (`v`); very clean toggle-based multi-selection (`m`/`c`) including megamerges (`n`) and gap-free multi-select diffs (`<CR>`); expandable file lists (`<Tab>`), `absorb` (`A`), global flags menu (`G`), and zero-config `vim.pack` auto-setup.
- **Trade-offs:** Early development, no tagged releases; intentionally smaller scope — interactive hunk splitting (`hunk.nvim`), conflict resolution (`jj-diffconflicts`), and `oplog` are still on the roadmap; no built-in diff viewer (relies on external diff plugins unless you bind your own).

### 5. `dont-be-evil-company/jujutsu.nvim` — *Batteries-Included Magit + Full Forge/PR Review*
- **Strengths:** Rewritten Magit/Neogit-style UX with **zero required plugin dependencies** (no `plenary.nvim`); **SemVer (`v2.3.0`)**; built-in side-by-side **DiffView**, built-in fuzzy finder (plus optional `telescope`/`fzf-lua`/`snacks`/`mini.pick`), built-in **`jjsigns`** gutter signs, built-in **`lualine`** integration, **3-pane checkbox conflict editor**, and annotate with file-history panel. Unrivaled **forge & PR/MR review suite** across GitHub, GitLab, Bitbucket Cloud, and Forgejo/Codeberg — including inline diff comments, threaded replies, review submission, issue/PR conversation panel with markdown rendering, CI run listing/cancellation, and workflow triggers.
- **Trade-offs:** Requires **Neovim >= 0.12**; **no user commands** (Lua API only — you must map or call `require("jujutsu").open()`); largest codebase (~27.4k LOC / 118 files); Bitbucket/Forgejo API review requires tokens/credentials.

---

## Which Should You Choose?

| If you want… | Best fit |
| --- | --- |
| A **`vim-fugitive`-style** single log hub with **inline diffs**, **3-way merge**, **`oplog`/`evolog`**, **workspaces**, and **zero optional deps** (and you run Nvim 0.13+) | **`jiejie.nvim`** |
| **Visual interactive modes** (rebase/squash/duplicate), **writable `jj://` buffers**, **`snacks.nvim` pickers**, documented Lua API, and the best docs/video guides (Nvim 0.11+) | **`jj.nvim`** |
| Authentic **Neogit/Magit** feel, **direct hunk/chunk commands** (`x`/`S`/`C`/`gs`), **`.jj/` filewatcher**, and broad picker support (`telescope`/`fzf-lua`/`mini.pick`/`snacks`) | **`neojj`** |
| A **tiny, fast, LazyGit-style** log view with **`difftastic.nvim`** diffs and effortless **multi-select batch ops** | **`yannvanhalewyn/jujutsu.nvim`** |
| **Magit-style** UI with **no required deps**, built-in **side-by-side DiffView**, **`jjsigns`**, **`lualine`**, **checkbox conflict editor**, and **full PR/MR code review & issue/CI hub** | **`dont-be-evil-company/jujutsu.nvim`** |

---

## Complementary Ecosystem Plugins

Regardless of which frontend you pick, these standalone plugins pair well with `jj` in Neovim:

- **[`julienvincent/hunk.nvim`](https://github.com/julienvincent/hunk.nvim)** — Interactive Neovim diff editor for `jj split` / `jj diffedit` / `jj squash -i`.
- **[`rafikdraoui/jj-diffconflicts`](https://github.com/rafikdraoui/jj-diffconflicts)** — Dedicated Neovim merge tool for `jj resolve`.
- **[`algmyr/vcsigns.nvim`](https://github.com/algmyr/vcsigns.nvim)** — VCS-agnostic sign gutter with `jj` support (if your frontend doesn't bundle one).
- **[`MrDwarf7/lazyjui.nvim`](https://github.com/MrDwarf7/lazyjui.nvim)** — Lightweight wrapper to launch the `jjui` TUI inside Neovim.

---

## References

- [jceb/jiejie.nvim](https://github.com/jceb/jiejie.nvim)
- [NicolasGB/jj.nvim](https://github.com/NicolasGB/jj.nvim) ([docs](https://jj.nicolasgb.com))
- [NicholasZolton/neojj](https://github.com/NicholasZolton/neojj)
- [yannvanhalewyn/jujutsu.nvim](https://github.com/yannvanhalewyn/jujutsu.nvim)
- [dont-be-evil-company/jujutsu.nvim](https://github.com/dont-be-evil-company/jujutsu.nvim)
- [Jujutsu Wiki — Vim & Neovim integration](https://github.com/jj-vcs/jj/wiki/Vim,-Neovim)
