local config = require("jiejie.config")
local jujutsu = require("jiejie.jujutsu")
local parsers = require("jiejie.parsers")
local system = require("jiejie.system")

--- Browser URL builder and opener for git forges (GitHub, GitLab, Gitea, Forgejo, Azure DevOps, SourceHut)
local M = {}

--- @enum HubType
M.HUB = {
  GITHUB = "GitHub",
  GITLAB = "GitLab",
  GITEA = "Gitea",
  FORGEJO = "Forgejo",
  AZURE = "Azure DevOps",
  SRHT = "SourceHut",
}

local DEFAULT_HUBS = {
  github = { "github.com" },
  gitlab = { "gitlab.com" },
  gitea = { "cloud.gitea.com" },
  forgejo = { "codeberg.org" },
  azure = { "dev.azure.com" },
  srht = { "git.sr.ht" },
}

--- @class ParsedRemoteUrl
--- @field host string Hostname
--- @field path string Repository path (with leading slash, without .git)
--- @field url string Normalized HTTPS base URL

--- Parse and normalize a git remote URL into an HTTPS base URL
--- @param raw_url string Git remote URL (HTTPS, SSH, SCP-like, git://, etc.)
--- @return ParsedRemoteUrl
function M.parse_remote_url(raw_url)
  local url = vim.trim(raw_url)
  local host, path

  local scheme_rest = url:match("^[%w+.-]+://(.+)$")
  if scheme_rest then
    scheme_rest = scheme_rest:gsub("[?#].*$", "")
    local authority, p = scheme_rest:match("^([^/]+)(/.*)$")
    if not authority then
      authority = scheme_rest
      p = ""
    end
    authority = authority:gsub("^[^@]+@", "")
    host = authority:gsub(":%d+$", "")
    path = p
  else
    local scp_host, scp_path = url:match("^[^@]+@([^:]+):(.+)$")
    if not scp_host then
      scp_host, scp_path = url:match("^([^:]+):(.+)$")
    end
    if scp_host and scp_path then
      host = scp_host
      path = "/" .. scp_path:gsub("^/+", "")
    end
  end

  assert(host and host ~= "" and path, "Unable to parse remote URL: " .. raw_url)

  -- Normalize Azure DevOps SSH URLs (ssh.dev.azure.com:v3/ORG/PROJECT/repo -> dev.azure.com/ORG/PROJECT/repo)
  if host == "ssh.dev.azure.com" then
    host = "dev.azure.com"
    path = path:gsub("^/v3/", "/")
  end

  path = path:gsub("/+$", ""):gsub("%.git$", "")

  return {
    host = host,
    path = path,
    url = "https://" .. host .. path,
  }
end

--- Detect the forge/hub type for a given hostname
--- @param host string Hostname
--- @param user_hubs? BrowseHubsConfiguration Optional user-configured hostnames
--- @return HubType
function M.detect_hub(host, user_hubs)
  local hubs_cfg = user_hubs or (config.get().browse and config.get().browse.hubs) or {}

  local function matches(key)
    for _, h in ipairs(DEFAULT_HUBS[key] or {}) do
      if h == host then
        return true
      end
    end
    for _, h in ipairs(hubs_cfg[key] or {}) do
      if h == host then
        return true
      end
    end
    return false
  end

  if matches("github") then
    return M.HUB.GITHUB
  elseif matches("gitlab") then
    return M.HUB.GITLAB
  elseif matches("gitea") then
    return M.HUB.GITEA
  elseif matches("forgejo") then
    return M.HUB.FORGEJO
  elseif matches("azure") then
    return M.HUB.AZURE
  elseif matches("srht") then
    return M.HUB.SRHT
  end

  -- Fallback to GitLab-compatible layout for unknown self-hosted forges
  return M.HUB.GITLAB
end

--- Percent-encode a string for URL path segments (preserving '/') or query values
--- @param str string
--- @param preserve_slash? boolean
--- @return string
local function url_encode(str, preserve_slash)
  return (str:gsub("([^%w%-_%.~])", function(c)
    if preserve_slash and c == "/" then
      return "/"
    end
    return string.format("%%%02X", string.byte(c))
  end))
end

--- Normalize Azure DevOps repository path to ensure `_git` is present before repo name
--- @param path string
--- @return string
local function normalize_azure_path(path)
  local parts = vim.split(path, "/", { plain = true, trimempty = true })
  if #parts >= 2 and parts[#parts - 1] ~= "_git" then
    table.insert(parts, #parts, "_git")
  end
  return "/" .. table.concat(parts, "/")
end

--- @class BrowseUrlOpts
--- @field remote_url string Raw or normalized git remote URL
--- @field ref string Branch/bookmark name or commit ID
--- @field ref_type? "branch" | "commit" Type of ref (defaults to "branch")
--- @field commit_view? boolean If true (and no path), build a commit URL
--- @field path? string Relative file or directory path within repository
--- @field is_dir? boolean Whether path is a directory
--- @field line1? integer Start line number (1-based)
--- @field line2? integer End line number (1-based)
--- @field hubs? BrowseHubsConfiguration Optional hub overrides (mainly for testing)

--- Build a forge web URL for a repository, ref, optional path, and optional line range
--- @param opts BrowseUrlOpts
--- @return string
function M.build_url(opts)
  local parsed = M.parse_remote_url(opts.remote_url)
  local hub = M.detect_hub(parsed.host, opts.hubs)
  local base_path = parsed.path
  if hub == M.HUB.AZURE then
    base_path = normalize_azure_path(base_path)
  end
  local base_url = "https://" .. parsed.host .. base_path

  local ref = opts.ref
  local ref_type = opts.ref_type or "branch"
  local rel_path = opts.path and opts.path:gsub("^/+", ""):gsub("/+$", "") or ""
  local has_path = rel_path ~= "" and rel_path ~= "."
  local is_dir = opts.is_dir == true or rel_path == "."

  if opts.commit_view and not has_path then
    if hub == M.HUB.GITLAB then
      return base_url .. "/-/commit/" .. url_encode(ref, true)
    end
    return base_url .. "/commit/" .. url_encode(ref, true)
  end

  local encoded_ref = url_encode(ref, true)
  local encoded_path = has_path and url_encode(rel_path, true) or ""

  local fragment = ""
  if has_path and not is_dir and opts.line1 then
    if hub == M.HUB.GITLAB then
      if opts.line2 and opts.line2 ~= opts.line1 then
        fragment = string.format("#L%d-%d", opts.line1, opts.line2)
      else
        fragment = string.format("#L%d", opts.line1)
      end
    elseif hub == M.HUB.SRHT then
      fragment = string.format("#L%d", opts.line1)
    elseif hub ~= M.HUB.AZURE then
      if opts.line2 and opts.line2 ~= opts.line1 then
        fragment = string.format("#L%d-L%d", opts.line1, opts.line2)
      else
        fragment = string.format("#L%d", opts.line1)
      end
    end
  end

  if hub == M.HUB.GITHUB then
    if has_path then
      local segment = is_dir and "tree" or "blob"
      return string.format("%s/%s/%s/%s%s", base_url, segment, encoded_ref, encoded_path, fragment)
    end
    return string.format("%s/tree/%s", base_url, encoded_ref)
  elseif hub == M.HUB.GITLAB then
    if has_path then
      local segment = is_dir and "tree" or "blob"
      return string.format("%s/-/%s/%s/%s%s", base_url, segment, encoded_ref, encoded_path, fragment)
    end
    return string.format("%s/-/tree/%s", base_url, encoded_ref)
  elseif hub == M.HUB.GITEA or hub == M.HUB.FORGEJO then
    local segment = ref_type == "commit" and "src/commit" or "src/branch"
    if has_path then
      return string.format("%s/%s/%s/%s%s", base_url, segment, encoded_ref, encoded_path, fragment)
    end
    return string.format("%s/%s/%s", base_url, segment, encoded_ref)
  elseif hub == M.HUB.AZURE then
    local prefix = ref_type == "commit" and "GC" or "GB"
    local url = string.format("%s?version=%s%s", base_url, prefix, url_encode(ref, true))
    if has_path then
      url = url .. "&path=" .. url_encode(rel_path, false)
      if not is_dir and opts.line1 then
        local line_end = (opts.line2 and opts.line2 >= opts.line1 and opts.line2 or opts.line1) + 1
        url = url .. string.format("&line=%d&lineEnd=%d&lineStartColumn=1&lineEndColumn=1", opts.line1, line_end)
      end
    end
    return url
  elseif hub == M.HUB.SRHT then
    if has_path then
      return string.format("%s/tree/%s/%s?view-source=%s", base_url, encoded_ref, encoded_path, fragment)
    end
    return string.format("%s/tree/%s?view-source=", base_url, encoded_ref)
  end

  error("Unsupported hub type: " .. tostring(hub))
end

--- @class BuildPrUrlOpts
--- @field remote_url string Source git remote URL
--- @field branch string Source branch/bookmark name
--- @field upstream_url? string Target/upstream git remote URL (defaults to remote_url)
--- @field target_branch? string Target branch/bookmark name (defaults to "main")
--- @field hubs? BrowseHubsConfiguration Optional hub overrides (mainly for testing)

--- Build a forge web URL for creating a new Pull Request / Merge Request
--- @param opts BuildPrUrlOpts
--- @return string
function M.build_pr_url(opts)
  local parsed = M.parse_remote_url(opts.remote_url)
  local upstream_parsed = opts.upstream_url and M.parse_remote_url(opts.upstream_url) or parsed
  assert(parsed.host == upstream_parsed.host, "Cannot create PR when upstream is on a different host: " .. upstream_parsed.host)

  local hub = M.detect_hub(parsed.host, opts.hubs)
  local target_branch = (opts.target_branch and opts.target_branch ~= "") and opts.target_branch or "main"
  local branch = opts.branch
  assert(branch and branch ~= "", "Source branch is required to create a PR")
  assert(
    not (parsed.path == upstream_parsed.path and branch == target_branch),
    "Cannot create PR when repository and branch are the same (" .. branch .. ")"
  )

  if hub == M.HUB.AZURE then
    error("Azure DevOps is not supported for PRs")
  elseif hub == M.HUB.SRHT then
    error("SourceHut is not supported for PRs")
  end

  local upstream_base_url = "https://" .. upstream_parsed.host .. upstream_parsed.path
  local parts = vim.split(parsed.path, "/", { plain = true, trimempty = true })
  assert(#parts >= 2, "Unable to extract owner and repository from remote path: " .. parsed.path)
  local owner = parts[#parts - 1]
  local repo = parts[#parts]

  if hub == M.HUB.GITHUB then
    return string.format(
      "%s/compare/%s...%s:%s:%s",
      upstream_base_url,
      url_encode(target_branch, true),
      url_encode(owner, false),
      url_encode(repo, false),
      url_encode(branch, true)
    )
  elseif hub == M.HUB.GITEA or hub == M.HUB.FORGEJO then
    return string.format(
      "%s/compare/%s...%s/%s:%s",
      upstream_base_url,
      url_encode(target_branch, true),
      url_encode(owner, false),
      url_encode(repo, false),
      url_encode(branch, true)
    )
  elseif hub == M.HUB.GITLAB then
    assert(parsed.path == upstream_parsed.path, "GitLab only supports PRs where the source and upstream repositories are the same")
    return string.format(
      "%s/-/merge_requests/new?merge_request%%5Bsource_branch%%5D=%s&merge_request%%5Btarget_branch%%5D=%s",
      upstream_base_url,
      url_encode(branch, false),
      url_encode(target_branch, false)
    )
  end

  error("Unsupported hub type for PR: " .. tostring(hub))
end

--- Get the git refspec for fetching an existing PR/MR by ID
--- @param hub HubType
--- @param pr_id string|integer
--- @return string
function M.get_pr_ref(hub, pr_id)
  local id = tostring(pr_id):gsub("^#", "")
  assert(id:match("^%d+$"), "Invalid PR ID: " .. tostring(pr_id))

  if hub == M.HUB.GITHUB or hub == M.HUB.GITEA or hub == M.HUB.FORGEJO then
    return "refs/pull/" .. id .. "/head"
  elseif hub == M.HUB.GITLAB then
    return "refs/merge-requests/" .. id .. "/head"
  elseif hub == M.HUB.AZURE then
    return "refs/pull/" .. id .. "/merge"
  elseif hub == M.HUB.SRHT then
    error("SourceHut does not support checking out PRs by ID")
  end

  error("Unsupported hub type for PR checkout: " .. tostring(hub))
end

local function cli_async(ctx, cmd, opts)
  return vim.async.run(function()
    return vim.async.await(function(cb)
      local done = false
      local function finish(val)
        if not done then
          done = true
          cb(val)
        end
      end
      local lopts = vim.tbl_extend("force", opts or {}, {
        on_exit = function(out)
          finish(out)
        end,
      })
      local res = jujutsu.cli(ctx, cmd, lopts)
      if type(res) == "table" and res.code ~= nil then
        finish(res)
      elseif not res then
        finish(nil)
      end
    end)
  end)
end

local function parse_remotes(out)
  if not out or out.code ~= 0 then
    error("Failed to list git remotes: " .. (out and out.stderr or ""))
  end
  local remotes = {}
  for _, line in ipairs(vim.split(out.stdout or "", "\n", { trimempty = true })) do
    local name, url = line:match("^(%S+)%s+(%S+)$")
    if name and url then
      table.insert(remotes, { name = name, url = url })
    end
  end
  assert(#remotes > 0, "No git remote found in repository")
  return remotes
end

local function select_remote(remotes, preferred_name)
  local target_name = preferred_name or (config.get().browse and config.get().browse.remote)
  if target_name and target_name ~= "" then
    for _, r in ipairs(remotes) do
      if r.name == target_name then
        return r
      end
    end
    error("Remote not found: " .. target_name)
  end

  local sorted = vim.list_extend({}, remotes)
  table.sort(sorted, function(a, b)
    if a.name == "origin" then
      return true
    elseif b.name == "origin" then
      return false
    end
    return a.name < b.name
  end)
  return sorted[1]
end

--- List all git remotes in the repository
--- @param ctx Context
--- @return { name: string, url: string }[]
function M.list_remotes(ctx)
  local out = jujutsu.cli(ctx, "git", {
    args = { "remote", "list" },
    error_on_failure = true,
  })
  return parse_remotes(out)
end

--- Select the best git remote for the repository
--- @param ctx Context
--- @param preferred_name? string
--- @return { name: string, url: string }
function M.get_remote(ctx, preferred_name)
  return select_remote(M.list_remotes(ctx), preferred_name)
end

--- Resolve a jj revision to a branch/bookmark or commit ID
--- @param ctx Context
--- @param remote_name string
--- @param revision? string
--- @param has_path boolean
--- @return { ref: string, ref_type: "branch" | "commit", commit_view: boolean }
function M.resolve_ref(ctx, remote_name, revision, has_path)
  if not revision or revision == "" or revision == "@" then
    local out = jujutsu.cli(ctx, "log", {
      args = {
        "--no-graph",
        "-r",
        "heads(::@ & bookmarks())",
        "-T",
        'remote_bookmarks.filter(|b| b.remote() != "git").map(|b| b.remote() ++ "\\t" ++ b.name()).join("\\n") ++ "\\n"',
      },
      error_on_failure = false,
    })
    local fallback_bm
    if out and out.code == 0 and out.stdout then
      for _, line in ipairs(vim.split(out.stdout, "\n", { trimempty = true })) do
        local r, bm = line:match("^([^\t]+)\t(.+)$")
        if r == remote_name then
          return { ref = bm, ref_type = "branch", commit_view = false }
        elseif bm and not fallback_bm then
          fallback_bm = bm
        end
      end
    end
    if fallback_bm then
      return { ref = fallback_bm, ref_type = "branch", commit_view = false }
    end

    local cid_out = jujutsu.cli(ctx, "log", {
      args = { "--no-graph", "-r", "@", "-T", "commit_id" },
      error_on_failure = true,
    })
    local commit_id = vim.trim(cid_out and cid_out.stdout or "")
    assert(commit_id ~= "", "Unable to determine commit ID for @")
    return { ref = commit_id, ref_type = "commit", commit_view = false }
  end

  if revision:match("^[0-9a-f]+$") and #revision == 40 then
    return { ref = revision, ref_type = "commit", commit_view = not has_path }
  end

  local out = jujutsu.cli(ctx, "log", {
    args = {
      "--no-graph",
      "-r",
      revision,
      "-T",
      'commit_id ++ "\\t" ++ remote_bookmarks.filter(|b| b.remote() != "git").map(|b| b.name()).join(",") ++ "\\n"',
    },
    error_on_failure = true,
  })
  local first_line = vim.split(out and out.stdout or "", "\n", { trimempty = true })[1] or ""
  local commit_id, bms = first_line:match("^([^\t]+)\t?(.*)$")
  assert(commit_id and commit_id ~= "", "Unable to resolve revision: " .. revision)

  if bms and bms ~= "" then
    for _, bm in ipairs(vim.split(bms, ",", { plain = true, trimempty = true })) do
      if bm == revision then
        return { ref = bm, ref_type = "branch", commit_view = false }
      end
    end
  end

  return { ref = commit_id, ref_type = "commit", commit_view = not has_path }
end

--- Inspect the current log/evolog/rev/file buffer to determine the browse target
--- @param ctx Context
--- @param opts? { object?: string, line1?: integer, line2?: integer }
--- @return { revision?: string, path?: string, is_dir?: boolean, line1?: integer, line2?: integer }
local function resolve_target(ctx, opts)
  local lopts = opts or {}
  local buf = vim.api.nvim_get_current_buf()
  local bufname = vim.api.nvim_buf_get_name(buf)

  local current_rel_path
  if vim.startswith(bufname, "jiejie://") then
    local url = parsers.parse_url(bufname)
    current_rel_path = url and url.path or nil
  elseif bufname ~= "" then
    local abs = vim.fn.fnamemodify(bufname, ":p")
    if vim.startswith(abs, ctx.root) then
      current_rel_path = vim.fn.trim(vim.fn.strpart(abs, #ctx.root), "/", 1)
    end
  end

  if lopts.object and lopts.object ~= "" then
    local obj_str = lopts.object
    if not obj_str:find(":", 1, true) then
      local stat = vim.uv.fs_stat(vim.fs.joinpath(ctx.root, obj_str))
      if stat then
        return {
          revision = "@",
          path = obj_str,
          is_dir = stat.type == "directory",
          line1 = lopts.line1,
          line2 = lopts.line2,
        }
      end
    end
    local parsed = parsers.parse_object(obj_str)
    if parsed then
      local path = parsed.filename
      if path == "%" then
        path = current_rel_path
      elseif path then
        local abs = vim.fn.fnamemodify(path, ":p")
        if vim.startswith(abs, ctx.root) then
          path = vim.fn.trim(vim.fn.strpart(abs, #ctx.root), "/", 1)
        end
      end
      local stat = path and vim.uv.fs_stat(vim.fs.joinpath(ctx.root, path)) or nil
      return {
        revision = parsed.change_id,
        path = path,
        is_dir = stat ~= nil and stat.type == "directory",
        line1 = lopts.line1,
        line2 = lopts.line2,
      }
    end
  end

  if vim.startswith(bufname, "jiejie://") then
    local url = parsers.parse_url(bufname)
    if url and url.is_log then
      local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
      local line = vim.fn.getbufoneline(buf, cursor_line)

      local change = parsers.parse_change(line, cursor_line)
      if change then
        return { revision = change.commit_id }
      end

      local file = parsers.parse_filename(line, cursor_line)
      if file then
        for ln = cursor_line - 1, 1, -1 do
          local c = parsers.parse_change(vim.fn.getbufoneline(buf, ln), ln)
          if c then
            return { revision = c.commit_id, path = file.filename }
          end
        end
      end

      -- Check if cursor is inside a diff hunk
      local uncount_removed = 0
      local found_hunk
      for ln = cursor_line, 1, -1 do
        local l = vim.fn.getbufoneline(buf, ln)
        if vim.startswith(l, "-") and not vim.startswith(l, "---") then
          uncount_removed = uncount_removed + 1
        end
        if not found_hunk then
          found_hunk = parsers.parse_hunk(l, ln, cursor_line - ln - 1 - uncount_removed)
        end
        local f = parsers.parse_filename(l, ln)
        if f then
          for cln = ln - 1, 1, -1 do
            local c = parsers.parse_change(vim.fn.getbufoneline(buf, cln), cln)
            if c then
              local target_line = found_hunk and math.max(1, found_hunk.end_line + found_hunk.cursor_offset) or nil
              return { revision = c.commit_id, path = f.filename, line1 = target_line }
            end
          end
          break
        end
        if parsers.parse_change(l, ln) then
          local c = parsers.parse_change(l, ln)
          return { revision = c and c.commit_id or nil }
        end
      end

      return { revision = "@" }
    elseif url and url.is_evolog then
      local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
      local evo_change = parsers.parse_evolog_change(vim.fn.getbufoneline(buf, cursor_line), cursor_line)
      if evo_change then
        return { revision = evo_change.id }
      end
      return { revision = url.revision or "@" }
    elseif url and url.path then
      return {
        revision = url.revision or "@",
        path = url.path,
        line1 = lopts.line1,
        line2 = lopts.line2,
      }
    end
  end

  if current_rel_path and current_rel_path ~= "" then
    local stat = vim.uv.fs_stat(vim.fs.joinpath(ctx.root, current_rel_path))
    return {
      revision = "@",
      path = current_rel_path,
      is_dir = stat ~= nil and stat.type == "directory",
      line1 = lopts.line1,
      line2 = lopts.line2,
    }
  end

  return { revision = "@" }
end

--- Open or copy the forge URL for the current file/revision
--- @param ctx Context
--- @param opts? { object?: string, line1?: integer, line2?: integer, copy?: boolean, remote?: string }
--- @return string url
function M.open(ctx, opts)
  local lopts = opts or {}
  local target = resolve_target(ctx, lopts)
  local has_path = target.path ~= nil and target.path ~= "" and target.path ~= "."
  local revision = target.revision

  local remote, resolved = vim.async.run(function()
    local remotes_task = cli_async(ctx, "git", {
      args = { "remote", "list" },
      error_on_failure = true,
    })

    local is_wc = not revision or revision == "" or revision == "@"
    local is_full_sha = not is_wc and revision:match("^[0-9a-f]+$") and #revision == 40
    local ref_task
    if is_wc then
      ref_task = cli_async(ctx, "log", {
        args = {
          "--no-graph",
          "-r",
          "heads(::@ & bookmarks())",
          "-T",
          'remote_bookmarks.filter(|b| b.remote() != "git").map(|b| b.remote() ++ "\\t" ++ b.name()).join("\\n") ++ "\\n"',
        },
        error_on_failure = false,
      })
    elseif not is_full_sha then
      ref_task = cli_async(ctx, "log", {
        args = {
          "--no-graph",
          "-r",
          revision,
          "-T",
          'commit_id ++ "\\t" ++ remote_bookmarks.filter(|b| b.remote() != "git").map(|b| b.name()).join(",") ++ "\\n"',
        },
        error_on_failure = true,
      })
    end

    local remotes = parse_remotes(vim.async.await(remotes_task))
    local sel_remote = select_remote(remotes, lopts.remote)

    local res
    if is_wc then
      local out = vim.async.await(ref_task)
      local fallback_bm
      if out and out.code == 0 and out.stdout then
        for _, line in ipairs(vim.split(out.stdout, "\n", { trimempty = true })) do
          local r, bm = line:match("^([^\t]+)\t(.+)$")
          if r == sel_remote.name then
            res = { ref = bm, ref_type = "branch", commit_view = false }
            break
          elseif bm and not fallback_bm then
            fallback_bm = bm
          end
        end
      end
      if not res and fallback_bm then
        res = { ref = fallback_bm, ref_type = "branch", commit_view = false }
      end
      if not res then
        local cid_out = vim.async.await(cli_async(ctx, "log", {
          args = { "--no-graph", "-r", "@", "-T", "commit_id" },
          error_on_failure = true,
        }))
        local commit_id = vim.trim(cid_out and cid_out.stdout or "")
        assert(commit_id ~= "", "Unable to determine commit ID for @")
        res = { ref = commit_id, ref_type = "commit", commit_view = false }
      end
    elseif is_full_sha then
      res = { ref = revision, ref_type = "commit", commit_view = not has_path }
    else
      local out = vim.async.await(ref_task)
      local first_line = vim.split(out and out.stdout or "", "\n", { trimempty = true })[1] or ""
      local commit_id, bms = first_line:match("^([^\t]+)\t?(.*)$")
      assert(commit_id and commit_id ~= "", "Unable to resolve revision: " .. revision)
      if bms and bms ~= "" then
        for _, bm in ipairs(vim.split(bms, ",", { plain = true, trimempty = true })) do
          if bm == revision then
            res = { ref = bm, ref_type = "branch", commit_view = false }
            break
          end
        end
      end
      if not res then
        res = { ref = commit_id, ref_type = "commit", commit_view = not has_path }
      end
    end

    return sel_remote, res
  end):wait()

  local url = M.build_url({
    remote_url = remote.url,
    ref = resolved.ref,
    ref_type = resolved.ref_type,
    commit_view = resolved.commit_view,
    path = target.path,
    is_dir = target.is_dir,
    line1 = target.line1,
    line2 = target.line2,
  })

  if lopts.copy then
    pcall(vim.fn.setreg, "+", url)
    vim.fn.setreg('"', url)
    vim.notify("Copied URL: " .. url, vim.log.levels.INFO)
  else
    vim.ui.open(url)
    vim.notify("Opening " .. url, vim.log.levels.INFO)
  end

  return url
end

--- Find a remote by name from a list of remotes
--- @param remotes { name: string, url: string }[]
--- @param name string
--- @return { name: string, url: string }?
local function find_remote(remotes, name)
  for _, r in ipairs(remotes) do
    if r.name == name then
      return r
    end
  end
  return nil
end

--- Open or copy the forge URL to create a new Pull Request / Merge Request
--- @param ctx Context
--- @param opts? { revision?: string, remote?: string, upstream_remote?: string, target_branch?: string, copy?: boolean }
--- @return string url
function M.open_pr(ctx, opts)
  local lopts = opts or {}
  local revision = lopts.revision
  if not revision or revision == "" then
    local target = resolve_target(ctx, {})
    revision = target.revision
  end

  local configured_branch = (lopts.target_branch and lopts.target_branch ~= "") and lopts.target_branch
    or (config.get().browse and config.get().browse.pr_branch)

  local source_remote, upstream_remote, bm_info, target_branch = vim.async.run(function()
    local remotes_task = cli_async(ctx, "git", {
      args = { "remote", "list" },
      error_on_failure = true,
    })

    local revset = (not revision or revision == "" or revision == "@") and "heads(::@ & bookmarks())" or revision
    local bm_task = cli_async(ctx, "log", {
      args = {
        "--no-graph",
        "-r",
        revset,
        "-T",
        'remote_bookmarks.filter(|b| b.remote() != "git").map(|b| b.remote() ++ "\\t" ++ b.name()).join("\\n") ++ "\\n"',
      },
      error_on_failure = false,
    })

    local branch_task
    if not configured_branch or configured_branch == "" then
      branch_task = cli_async(ctx, "log", {
        args = {
          "--no-graph",
          "-r",
          "trunk()",
          "-T",
          'remote_bookmarks.filter(|b| b.remote() != "git").map(|b| b.name()).join("\\n") ++ "\\n"',
        },
        error_on_failure = false,
      })
    end

    local remotes = parse_remotes(vim.async.await(remotes_task))
    local src_remote = select_remote(remotes, lopts.remote)

    local bm_out = vim.async.await(bm_task)
    local resolved_bm
    local fallback
    if bm_out and bm_out.code == 0 and bm_out.stdout then
      for _, line in ipairs(vim.split(bm_out.stdout, "\n", { trimempty = true })) do
        local r, bm = line:match("^([^\t]+)\t(.+)$")
        if r and bm then
          if revision and revision ~= "" and revision ~= "@" and bm == revision then
            resolved_bm = { bookmark = bm, remote = r }
            break
          elseif r == src_remote.name then
            resolved_bm = { bookmark = bm, remote = r }
            break
          elseif not fallback then
            fallback = { bookmark = bm, remote = r }
          end
        end
      end
    end
    resolved_bm = resolved_bm or fallback
    if not resolved_bm then
      error("No pushed remote bookmark found for revision: " .. (revision or "@") .. ". Push a bookmark first.")
    end

    if not lopts.remote and resolved_bm.remote then
      src_remote = find_remote(remotes, resolved_bm.remote) or src_remote
    end

    local pr_remote_name = lopts.upstream_remote or (config.get().browse and config.get().browse.pr_remote)
    local up_remote
    if pr_remote_name and pr_remote_name ~= "" then
      up_remote = find_remote(remotes, pr_remote_name)
      assert(up_remote, "Upstream remote not found: " .. pr_remote_name)
    else
      up_remote = find_remote(remotes, "upstream") or src_remote
    end

    local branch = configured_branch
    if not branch or branch == "" then
      local branch_out = vim.async.await(branch_task)
      if branch_out and branch_out.code == 0 and branch_out.stdout then
        local first = vim.split(branch_out.stdout, "\n", { trimempty = true })[1]
        if first and first ~= "" then
          branch = first
        end
      end
      branch = branch or "main"
    end

    return src_remote, up_remote, resolved_bm, branch
  end):wait()

  local url = M.build_pr_url({
    remote_url = source_remote.url,
    branch = bm_info.bookmark,
    upstream_url = upstream_remote.url,
    target_branch = target_branch,
  })

  if lopts.copy then
    pcall(vim.fn.setreg, "+", url)
    vim.fn.setreg('"', url)
    vim.notify("Copied PR URL: " .. url, vim.log.levels.INFO)
  else
    vim.ui.open(url)
    vim.notify("Opening " .. url, vim.log.levels.INFO)
  end

  return url
end

--- Fetch and check out an existing Pull Request / Merge Request by ID
--- @param ctx Context
--- @param pr_id string|integer PR/MR numeric ID (leading '#' is allowed)
--- @param opts? { remote?: string, edit?: boolean, hubs?: BrowseHubsConfiguration, on_exit?: fun() }
function M.checkout_pr(ctx, pr_id, opts)
  local lopts = opts or {}
  local id = tostring(pr_id):gsub("^#", "")
  assert(id:match("^%d+$"), "Invalid PR ID: " .. tostring(pr_id))

  local api = require("jiejie.api")
  vim.async.run(function()
    local remotes_task = cli_async(ctx, "git", {
      args = { "remote", "list" },
      error_on_failure = true,
    })
    local git_root_task = cli_async(ctx, "git", {
      args = { "root" },
      error_on_failure = false,
    })

    local remotes = parse_remotes(vim.async.await(remotes_task))
    local remote
    local preferred = lopts.remote or (config.get().browse and config.get().browse.pr_remote)
    if preferred and preferred ~= "" then
      remote = find_remote(remotes, preferred)
      assert(remote, "Remote not found: " .. preferred)
    else
      remote = find_remote(remotes, "upstream") or select_remote(remotes)
    end

    local parsed = M.parse_remote_url(remote.url)
    local hub = M.detect_hub(parsed.host, lopts.hubs)
    local pr_ref = M.get_pr_ref(hub, id)
    local local_branch = "pr/" .. id

    local git_dir_out = vim.async.await(git_root_task)
    local git_dir = git_dir_out and git_dir_out.code == 0 and vim.trim(git_dir_out.stdout or "") or nil
    local git_args = {}
    if git_dir and git_dir ~= "" then
      vim.list_extend(git_args, { "--git-dir", git_dir })
    end
    vim.list_extend(git_args, { "fetch", remote.name, "+" .. pr_ref .. ":refs/heads/" .. local_branch })

    local fetch_out = vim.async.await(function(cb)
      local done = false
      local function finish(val)
        if not done then
          done = true
          cb(val)
        end
      end
      local res = system.exec(ctx, "git", {
        args = git_args,
        set_busy_lock = true,
        on_exit = function(out)
          finish(out)
        end,
      })
      if type(res) == "table" and res.code ~= nil then
        finish(res)
      elseif not res then
        finish(nil)
      end
    end)

    if not fetch_out or fetch_out.code ~= 0 then
      vim.schedule(function()
        vim.notify("Failed to fetch PR #" .. id .. " from " .. remote.name .. ": " .. (fetch_out and fetch_out.stderr or ""), vim.log.levels.ERROR)
      end)
      return
    end

    local import_out = vim.async.await(cli_async(ctx, "git", { args = { "import" } }))
    if not import_out or import_out.code ~= 0 then
      vim.schedule(function()
        vim.notify("Failed to import git refs for PR #" .. id .. ": " .. (import_out and import_out.stderr or ""), vim.log.levels.ERROR)
      end)
      return
    end

    local action = lopts.edit and "edit" or "new"
    vim.async.await(function(cb)
      local done = false
      local function finish(val)
        if not done then
          done = true
          cb(val)
        end
      end
      local res = api.cli(ctx, action, {
        args = { local_branch },
        on_exit = function(out)
          finish(out)
        end,
      })
      if type(res) == "table" and res.code ~= nil then
        finish(res)
      elseif not res then
        finish(nil)
      end
    end)

    vim.schedule(function()
      vim.notify("Checked out PR #" .. id .. " (" .. local_branch .. ")", vim.log.levels.INFO)
      if lopts.on_exit then
        lopts.on_exit()
      end
    end)
  end)
end

return M
