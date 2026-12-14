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

--- @class Configuration
--- @field excluded_revset? string Excluded revset expression that is applied to the log view and bookmark / tag selection, see https://docs.jj-vcs.dev/latest/revsets/
--- @field default_view? integer Default view
--- @field dynamic_views? table<LogView> Custom views, see https://docs.jj-vcs.dev/latest/revsets/
--- @field log_revisions? integer The number revisions shown by default in the log
--- @field browse? BrowseConfiguration Configuration for :Jbrowse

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

return M
