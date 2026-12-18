--- @class BrowseHubsConfiguration
--- @field github? string[] Custom hostnames for GitHub
--- @field gitlab? string[] Custom hostnames for GitLab
--- @field gitea? string[] Custom hostnames for Gitea
--- @field forgejo? string[] Custom hostnames for Forgejo
--- @field azure? string[] Custom hostnames for Azure DevOps
--- @field srht? string[] Custom hostnames for SourceHut

--- @class BrowseConfiguration
--- @field hubs? BrowseHubsConfiguration Custom hostnames per forge type
--- @field remote? string Default git remote name
--- @field pr_remote? string Default target/upstream git remote name for PRs (defaults to "upstream" if present)
--- @field pr_branch? string Default target branch name for PRs (defaults to trunk bookmark or "main")

--- @alias MappingOverride string | string[] | false

--- @class MappingsConfiguration
--- @field log? table<string, MappingOverride> Key remappings or disables (`false`) for the status log buffer
--- @field oplog? table<string, MappingOverride> Key remappings or disables (`false`) for the operation log buffer
--- @field evolog? table<string, MappingOverride> Key remappings or disables (`false`) for the evolution log buffer
--- @field annotate? table<string, MappingOverride> Key remappings or disables (`false`) for the annotate buffer
--- @field object? table<string, MappingOverride> Key remappings or disables (`false`) for jiejie:// revision blob and commit buffers

--- @class Configuration
--- @field excluded_revset? string Excluded revset expression that is applied to the log view and bookmark / tag selection, see https://docs.jj-vcs.dev/latest/revsets/
--- @field default_view? integer Default view
--- @field dynamic_views? table<LogView> Custom views, see https://docs.jj-vcs.dev/latest/revsets/
--- @field log_revisions? integer The number revisions shown by default in the log
--- @field browse? BrowseConfiguration Configuration for :Jbrowse
--- @field mappings? MappingsConfiguration Custom keybinding overrides or disables (`false`)

--- @type Configuration
local DEFAULT_CONFIG = {
  excluded_revset = "",
  -- default_view = 1,
  dynamic_views = {},
  log_revisions = 10,
  browse = {
    hubs = {
      github = {},
      gitlab = {},
      gitea = {},
      forgejo = {},
      azure = {},
      srht = {},
    },
    remote = nil,
    pr_remote = nil,
    pr_branch = nil,
  },
  mappings = {
    log = {},
    oplog = {},
    evolog = {},
    annotate = {},
    object = {},
  },
}

--- @type Configuration
local CONFIG = vim.deepcopy(DEFAULT_CONFIG)

--- User configuration options
local M = {}

--- Update the configuration
--- @param config Configuration User configuration
M.update = function(config)
  CONFIG = vim.tbl_deep_extend("force", CONFIG, config)
end

--- Retrieve configuration
--- @return Configuration
M.get = function()
  return CONFIG
end

--- Resolve effective key(s) for a mapping after applying `mappings` config overrides.
--- @param kind "log" | "oplog" | "evolog" | "annotate" | "object"
--- @param default_keys string | string[]
--- @return string[] effective_keys, string[] plug_keys
M.resolve_mapping_keys = function(kind, default_keys)
  local raw = type(default_keys) == "string" and { default_keys } or default_keys
  local mappings_cfg = CONFIG.mappings or {}
  local kind_cfg = mappings_cfg[kind] or {}
  local effective = {}
  local plugs = {}
  for _, key in ipairs(raw) do
    local override = kind_cfg[key]
    if override == nil and mappings_cfg[key] ~= nil and key ~= "log" and key ~= "oplog" and key ~= "evolog" and key ~= "annotate" and key ~= "object" then
      override = mappings_cfg[key]
    end
    if override == false then
      -- disabled
    elseif type(override) == "string" then
      if override ~= "" then
        table.insert(effective, override)
        table.insert(plugs, key)
      end
    elseif type(override) == "table" then
      for _, k in ipairs(override) do
        if type(k) == "string" and k ~= "" then
          table.insert(effective, k)
          table.insert(plugs, key)
        end
      end
    else
      table.insert(effective, key)
      table.insert(plugs, key)
    end
  end
  return effective, plugs
end

return M
