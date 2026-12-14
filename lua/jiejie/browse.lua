local config = require("jiejie.config")
local jujutsu = require("jiejie.jujutsu")
local parsers = require("jiejie.parsers")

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

--- Select the best git remote for the repository
--- @param ctx Context
--- @param preferred_name? string
--- @return { name: string, url: string }
function M.get_remote(ctx, preferred_name)
  local out = jujutsu.cli(ctx, "git", {
    args = { "remote", "list" },
    error_on_failure = true,
  })
  local remotes = {}
  for _, line in ipairs(vim.split(out and out.stdout or "", "\n", { trimempty = true })) do
    local name, url = line:match("^(%S+)%s+(%S+)$")
    if name and url then
      table.insert(remotes, { name = name, url = url })
    end
  end
  assert(#remotes > 0, "No git remote found in repository")

  local target_name = preferred_name or (config.get().browse and config.get().browse.remote)
  if target_name and target_name ~= "" then
    for _, r in ipairs(remotes) do
      if r.name == target_name then
        return r
      end
    end
    error("Remote not found: " .. target_name)
  end

  table.sort(remotes, function(a, b)
    if a.name == "origin" then
      return true
    elseif b.name == "origin" then
      return false
    end
    return a.name < b.name
  end)
  return remotes[1]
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
  local remote = M.get_remote(ctx, lopts.remote)
  local has_path = target.path ~= nil and target.path ~= "" and target.path ~= "."
  local resolved = M.resolve_ref(ctx, remote.name, target.revision, has_path)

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

return M
