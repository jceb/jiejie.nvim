-- tests/my_plugin_spec.lua
local eq = assert.are.same

describe("jiejie parse_change", function()
  --

  it("When parsing data that doesn't have a change id, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_change("│ ○  tw	†(empty) ‡an empty commit⌠⌡∫∬∭∮∴∵∶∷∼∾", 23)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing data that has an empty string as change id, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_change("│ ○  tw	†(empty) ‡an empty commit⌠⌡∫∬∭∮∴ ∵∶∷∼∾", 23)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing an empty change, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_change(
      "│ ○  tw	†(empty) ‡an empty commit⌠⌡∫∬∭∮∴twqqkoqtxpxvypunpwqvyyrxnyxyzqtw∵test@localhost∶∷commitid123∼∾1",
      23
    )
    local expected = {
      status = "○",
      id = "twqqkoqtxpxvypunpwqvyyrxnyxyzqtw",
      id_short = "tw",
      empty = true,
      description_first_line = "an empty commit",
      bookmarks = {},
      tags = {},
      git_head = false,
      conflict = false,
      workspaces = {},
      immutable = false,
      email = "test@localhost",
      linenr = 23,
      divergent = false,
      commit_id = "commitid123",
      current_working_copy = false,
      parents = 1,
    }
    eq(expected, result)
  end)

  it("When parsing a change with no description, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_change(
      "│ ○  tp??	†‡(no description set)⌠⌡∫∬∭∮∴tpxnqwvtqmstolzlosssvrvspxlqnxwx∵test@localhost∶ divergent∷commitid123∼ current working copy∾2",
      23
    )
    local expected = {
      status = "○",
      id = "tpxnqwvtqmstolzlosssvrvspxlqnxwx",
      id_short = "tp",
      empty = false,
      description_first_line = "",
      bookmarks = {},
      tags = {},
      git_head = false,
      conflict = false,
      workspaces = {},
      immutable = false,
      email = "test@localhost",
      linenr = 23,
      divergent = true,
      commit_id = "commitid123",
      current_working_copy = true,
      parents = 2,
    }
    eq(expected, result)
  end)

  it("When parsing an empty change with no description, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_change(
      "@  x??	†(empty) ‡(no description set)⌠⌡∫∬∭∮∴xozstosssuwtrousmqqtqvlvyvrwzvot∵test@localhost∶ divergent∷commitid123∼ current working copy∾2",
      23
    )
    local expected = {
      status = "@",
      id = "xozstosssuwtrousmqqtqvlvyvrwzvot",
      id_short = "x",
      empty = true,
      description_first_line = "",
      bookmarks = {},
      tags = {},
      git_head = false,
      conflict = false,
      workspaces = {},
      immutable = false,
      email = "test@localhost",
      linenr = 23,
      divergent = true,
      commit_id = "commitid123",
      current_working_copy = true,
      parents = 2,
    }
    eq(expected, result)
  end)

  it("When parsing an empty root change, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_change(
      "◆  p	†‡docs: add priorities to roadmap⌠ main⌡∫ git_head()∬∭∮ immutable∴pynyrqkzpllmxlmpvvvwttzosvktvvkx∵test@localhost∶∷commitid123∼ current working copy∾2",
      23
    )
    local expected = {
      status = "◆",
      id = "pynyrqkzpllmxlmpvvvwttzosvktvvkx",
      id_short = "p",
      empty = false,
      description_first_line = "docs: add priorities to roadmap",
      bookmarks = { "main" },
      tags = {},
      git_head = true,
      conflict = false,
      workspaces = {},
      immutable = true,
      email = "test@localhost",
      linenr = 23,
      divergent = false,
      commit_id = "commitid123",
      current_working_copy = true,
      parents = 2,
    }
    eq(expected, result)
  end)

  it("When parsing a change with a conflict, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_change(
      "×    zp	†(empty) ‡conflict⌠⌡∫∬ conflict∭∮∴zplkxtnmsxsqwqouxsqwukmqompttzyx∵ test@localhost∶∷dcb3f36628d22c44e4c40a92595a0c63e4bd7f91∼∾2",
      23
    )
    local expected = {
      status = "×",
      id = "zplkxtnmsxsqwqouxsqwukmqompttzyx",
      id_short = "zp",
      empty = true,
      description_first_line = "conflict",
      bookmarks = {},
      tags = {},
      git_head = false,
      conflict = true,
      workspaces = {},
      immutable = false,
      email = "test@localhost",
      linenr = 23,
      divergent = false,
      commit_id = "dcb3f36628d22c44e4c40a92595a0c63e4bd7f91",
      current_working_copy = false,
      parents = 2,
    }
    eq(expected, result)
  end)

  it("When parsing a change with workspace names, the parser shall yield the workspaces list", function()
    local result = require("jiejie.parsers").parse_change(
      "@  zp	†(empty) ‡work in progress⌠ main⌡∫∬ conflict∭ default@ feat-ws@∮∴zplkxtnmsxsqwqouxsqwukmqompttzyx∵ test@localhost∶∷dcb3f36628d22c44e4c40a92595a0c63e4bd7f91∼ current working copy∾1",
      23
    )
    local expected = {
      status = "@",
      id = "zplkxtnmsxsqwqouxsqwukmqompttzyx",
      id_short = "zp",
      empty = true,
      description_first_line = "work in progress",
      bookmarks = { "main" },
      tags = {},
      git_head = false,
      conflict = true,
      workspaces = { "default@", "feat-ws@" },
      immutable = false,
      email = "test@localhost",
      linenr = 23,
      divergent = false,
      commit_id = "dcb3f36628d22c44e4c40a92595a0c63e4bd7f91",
      current_working_copy = true,
      parents = 1,
    }
    eq(expected, result)
  end)

  it("When parsing a change in a complex multi-column graph with wide spacing, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_change(
      "◆   │  qmk	†‡src/pages/de/trainings/kubernetes.astro aktualisiert⌠⌡∫∬∭∮ immutable∴qmktnnnszvzxyrvuzlrsnumomtxzxnnz∵ test@localhost∶∷83acb7060334046bdba3e170a2184020e3336fb9∼∾1",
      23
    )
    local expected = {
      status = "◆",
      id = "qmktnnnszvzxyrvuzlrsnumomtxzxnnz",
      id_short = "qmk",
      empty = false,
      description_first_line = "src/pages/de/trainings/kubernetes.astro aktualisiert",
      bookmarks = {},
      tags = {},
      git_head = false,
      conflict = false,
      workspaces = {},
      immutable = true,
      email = "test@localhost",
      linenr = 23,
      divergent = false,
      commit_id = "83acb7060334046bdba3e170a2184020e3336fb9",
      current_working_copy = false,
      parents = 1,
    }
    eq(expected, result)
  end)

  it("When parsing a change in a graph with multiple trailing columns, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_change(
      "◆ │ │  qxzu	†‡fix(kubernetes): correct typos⌠⌡∫∬∭∮ immutable∴qxzulopvowxuowpxlwutryqtmxuzmtxz∵ test@localhost∶∷b26cec969b3e8bd27ec719689d945ac3b3cae260∼∾1",
      23
    )
    local expected = {
      status = "◆",
      id = "qxzulopvowxuowpxlwutryqtmxuzmtxz",
      id_short = "qxzu",
      empty = false,
      description_first_line = "fix(kubernetes): correct typos",
      bookmarks = {},
      tags = {},
      git_head = false,
      conflict = false,
      workspaces = {},
      immutable = true,
      email = "test@localhost",
      linenr = 23,
      divergent = false,
      commit_id = "b26cec969b3e8bd27ec719689d945ac3b3cae260",
      current_working_copy = false,
      parents = 1,
    }
    eq(expected, result)
  end)

  it("When parsing a graph connector line without a change, the parser shall yield nil", function()
    eq(nil, require("jiejie.parsers").parse_change("├─╮", 23))
    eq(nil, require("jiejie.parsers").parse_change("│ ├─╮", 23))
  end)

  --
end)

describe("jiejie parse_evolog_change", function()
  --

  it("When parsing data that doesn't have a change id, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_evolog_change("│  -- operation ecdd9134f978 describe commit d4674573653a566b274ddd8a704f52695cac7e52", 23)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing an empty change, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_evolog_change("@  ts test@localhost 2026-03-10 12:20:04 default@ 5a3ce4f3", 23)
    local expected = {
      status = "@",
      id = "ts",
      id_short = "ts",
      -- commit_id = "5a3ce4f3",
      email = "test@localhost",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing an empty change, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_evolog_change("○  ts/1 test@localhost 2026-03-10 12:19:57 d4674573 (hidden)", 23)
    local expected = {
      status = "○",
      id = "ts/1",
      id_short = "ts/1",
      -- commit_id = "d4674573",
      email = "test@localhost",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing an evolog change in a multi-column graph, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_evolog_change("◆   │  ts/1 test@localhost 2026-03-10 12:19:57 d4674573 (hidden)", 23)
    local expected = {
      status = "◆",
      id = "ts/1",
      id_short = "ts/1",
      email = "test@localhost",
      linenr = 23,
    }
    eq(expected, result)
  end)

  --
end)

describe("jiejie parse_oplog_change", function()
  --

  it("When parsing data that doesn't have a change id, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_oplog_change("@  test@localhost now, lasted 118 milliseconds", 23)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing an empty change, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_oplog_change("@  034746053c39 test@localhost now, lasted 118 milliseconds", 23)
    local expected = {
      status = "@",
      id = "034746053c39",
      email = "test@localhost",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing an empty change, the parser shall yield the correct status and id", function()
    local result = require("jiejie.parsers").parse_oplog_change("○  034746053c39 test@localhost now, lasted 118 milliseconds", 23)
    local expected = {
      status = "○",
      id = "034746053c39",
      email = "test@localhost",
      linenr = 23,
    }
    eq(expected, result)
  end)

  --
end)

describe("jiejie parse_object", function()
  --

  it("When parsing an empty string, the parser shall yield an object with @ as change_id", function()
    local result = require("jiejie.parsers").parse_object("")
    local expected = {
      change_id = "@",
      work_tree = nil,
      filename = nil,
    }
    eq(expected, result)
  end)

  it("When parsing the filename separator, the parser shall yield an object with @ as change_id", function()
    local result = require("jiejie.parsers").parse_object(":")
    local expected = {
      change_id = "@",
      work_tree = nil,
      filename = nil,
    }
    eq(expected, result)
  end)

  it("When parsing a change id, the parser shall yield an object with the change_id", function()
    local result = require("jiejie.parsers").parse_object("main")
    local expected = {
      change_id = "main",
      work_tree = nil,
      filename = nil,
    }
    eq(expected, result)
  end)

  it("When parsing a change id that has a trailing filename separator, the parser shall yield an object with the change_id", function()
    local result = require("jiejie.parsers").parse_object("main:")
    local expected = {
      change_id = "main",
      work_tree = nil,
      filename = nil,
    }
    eq(expected, result)
  end)

  it("When parsing a filename without a change id, the parser shall yield an object with @ as change_id", function()
    local result = require("jiejie.parsers").parse_object(":file")
    local expected = {
      change_id = "@",
      work_tree = nil,
      filename = "file",
    }
    eq(expected, result)
  end)

  it("When parsing a filename with a change id, the parser shall yield with the change_id", function()
    local result = require("jiejie.parsers").parse_object("main:file")
    local expected = {
      change_id = "main",
      work_tree = nil,
      filename = "file",
    }
    eq(expected, result)
  end)

  it("When parsing a work tree without a change id, the parser shall yield an object with @ as change_id", function()
    local result = require("jiejie.parsers").parse_object(":(tree)")
    local expected = {
      change_id = "@",
      work_tree = "tree",
      filename = nil,
    }
    eq(expected, result)
  end)

  it("When parsing a work tree with a change id and a file name, the parser shall yield an object with the change_id and filename", function()
    local result = require("jiejie.parsers").parse_object("main:(tree)my/file123.txt")
    local expected = {
      change_id = "main",
      work_tree = "tree",
      filename = "my/file123.txt",
    }
    eq(expected, result)
  end)

  --
end)

describe("jiejie parse_filename", function()
  --

  it("When parsing an empty string, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_filename("", 23)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing an unknown modification, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_filename("│  X lua/jiejie/buffer.lua", 23)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing an invalid line that looks like a file name, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_filename("  r = function(opts)", 23)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a modified filename, the parser shall yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("│  M lua/jiejie/buffer.lua", 23)
    local expected = {
      modification = "M",
      filename = "lua/jiejie/buffer.lua",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing an added filename, the parser shall yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("│  A lua/jiejie/log_diff.lua", 23)
    local expected = {
      modification = "A",
      filename = "lua/jiejie/log_diff.lua",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing a deleted filename, the parser shall yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("│  D lua/jiejie/log_diff.lua", 23)
    local expected = {
      modification = "D",
      filename = "lua/jiejie/log_diff.lua",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing a renamed filename, the parser shall adjust and yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("│  R lua/jiejie/{log_diff => log_duff}.lua", 23)
    local expected = {
      modification = "R",
      filename = "lua/jiejie/log_duff.lua",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing an empty source directory, the parser shall adjust and yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("│  R lua/jiejie/{ => log_duff}.lua", 23)
    local expected = {
      modification = "R",
      filename = "lua/jiejie/log_duff.lua",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing an empty target directory, the parser shall adjust and yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("│  R lua/jiejie/{log_duff => }.lua", 23)
    local expected = {
      modification = "R",
      filename = "lua/jiejie/.lua",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing a copied filename, the parser shall adjust and yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("│  C lua/{jiejie => test}/log_diff.lua", 23)
    local expected = {
      modification = "C",
      filename = "lua/test/log_diff.lua",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing a copied filename that has an empty source, the parser shall adjust and yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("│  C lua/{ => test}/log_diff.lua", 23)
    local expected = {
      modification = "C",
      filename = "lua/test/log_diff.lua",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing a filename that has multiple replacement section, the parser shall adjust and yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("│  C lua/{x => test}/{log_diff => log_duff}.lua", 23)
    local expected = {
      modification = "C",
      filename = "lua/test/log_duff.lua",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing a filename in a complex multi-column graph with wide spacing, the parser shall yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("│   │  M src/pages/de/trainings/kubernetes.astro", 23)
    local expected = {
      modification = "M",
      filename = "src/pages/de/trainings/kubernetes.astro",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing a filename after a merged graph branch, the parser shall yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("├─╯ │  M src/pages/trainings/kubernetes.astro", 23)
    local expected = {
      modification = "M",
      filename = "src/pages/trainings/kubernetes.astro",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing a filename with an elided graph marker, the parser shall yield the filename", function()
    local result = require("jiejie.parsers").parse_filename("~  M src/pages/technology.astro", 23)
    local expected = {
      modification = "M",
      filename = "src/pages/technology.astro",
      linenr = 23,
    }
    eq(expected, result)
  end)

  it("When parsing a filename without a leading pipe sign (leading spaces), the parser shall yield the filename", function()
    eq({
      modification = "M",
      filename = "file3.txt",
      linenr = 23,
    }, require("jiejie.parsers").parse_filename("   M file3.txt", 23))
    eq({
      modification = "A",
      filename = "lua/jiejie/new.lua",
      linenr = 24,
    }, require("jiejie.parsers").parse_filename("     A lua/jiejie/new.lua", 24))
    eq(nil, require("jiejie.parsers").parse_filename("  M too_few_spaces.txt", 25))
  end)

  --
end)

describe("jiejie join_url", function()
  --

  it("When parsing a URL that is constructed via join_url, the parser shall yield the url and decode the revision", function()
    local result = require("jiejie.parsers").parse_url(require("jiejie.parsers").join_url({
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      root = ".",
      revision = "revision/2",
      path = "x/y",
      workspace = "default",
    }))
    local expected = {
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      scheme = "jiejie://",
      revision = "revision/2",
      root = vim.fn.getcwd(),
      path = "x/y",
      workspace = "default",
    }
    eq(expected, result)
  end)

  it("When joining a URL, special characters shall be URL-encoded in the resulting filename", function()
    local result = require("jiejie.parsers").join_url({
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      root = ".",
      revision = "revision/2",
      path = "x/y",
      workspace = "default",
    })
    local expected = "jiejie://./.jj/default/rev/revision%2F2/x/y"
    eq(expected, result)
  end)

  it("When joining a URL that is pointing change @, then the local file name shall be returned", function()
    local result = require("jiejie.parsers").join_url({
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      root = ".",
      revision = "@",
      path = "x/y",
      workspace = "default",
    })
    local expected = "./x/y"
    eq(expected, result)
  end)

  it("When joining a URL that is pointing to the current working copy, then the local file name shall be returned", function()
    local result = require("jiejie.parsers").join_url({
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      root = ".",
      revision = "revision/2",
      path = "x/y",
      workspace = "default",
      current_working_copy = true,
    })
    local expected = "./x/y"
    eq(expected, result)
  end)

  it("When joining a URL that is referencing a oplog version, then the proper URL is created", function()
    local result = require("jiejie.parsers").join_url({
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = true,
      root = ".",
      revision = "revision/2",
      path = "x/y",
      workspace = "default",
      current_working_copy = true,
    })
    local expected = "jiejie://./.jj/default/oprev/revision%2F2/x/y"
    eq(expected, result)
  end)

  --
end)

describe("jiejie parse_url", function()
  --

  it("When parsing an empty string, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_url("")
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a URL that doesn't have a root directory, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_url("jiejie://")
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a URL that doesn't contain a .jj directory, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_url("jiejie://.")
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a URL that doesn't contain a .jj directory, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_url("jiejie://./")
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a URL that doesn't contain a revision, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_url("jiejie://./.jj/")
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a URL that points to the evolog, the parser shall yield the url", function()
    local result = require("jiejie.parsers").parse_url("jiejie://./.jj/default/evolog/revision")
    local expected = {
      is_log = false,
      is_oplog = false,
      is_evolog = true,
      is_oprev = false,
      scheme = "jiejie://",
      revision = "revision",
      root = vim.fn.getcwd(),
      path = nil,
      workspace = "default",
    }
    eq(expected, result)
  end)

  it("When parsing a URL that points to the evolog with a url-encoded revision, the parser shall yield the url and decode the revision", function()
    local result = require("jiejie.parsers").parse_url("jiejie://./.jj/default/log/revision\\%2F2")
    local expected = {
      is_log = true,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      scheme = "jiejie://",
      revision = "revision\\/2",
      root = vim.fn.getcwd(),
      path = nil,
      workspace = "default",
    }
    eq(expected, result)
  end)

  it("When parsing a URL that is constructed via join_url, the parser shall yield the url and decode the revision", function()
    local result = require("jiejie.parsers").parse_url(require("jiejie.parsers").join_url({
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      root = ".",
      revision = "revision/2",
      path = "x/y",
      workspace = "default",
    }))
    local expected = {
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      scheme = "jiejie://",
      revision = "revision/2",
      root = vim.fn.getcwd(),
      path = "x/y",
      workspace = "default",
    }
    eq(expected, result)
  end)

  it("When parsing a URL that points to the oplog, the parser shall yield the url", function()
    local result = require("jiejie.parsers").parse_url("jiejie://./.jj/default/oplog/index")
    local expected = {
      is_log = false,
      is_oplog = true,
      is_evolog = false,
      is_oprev = false,
      scheme = "jiejie://",
      root = vim.fn.getcwd(),
      path = nil,
      workspace = "default",
    }
    eq(expected, result)
  end)

  it("When parsing a URL that points to the repository index, the parser shall yield the url", function()
    local result = require("jiejie.parsers").parse_url("jiejie://./.jj/default/log/index")
    local expected = {
      is_log = true,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      scheme = "jiejie://",
      root = vim.fn.getcwd(),
      path = nil,
      workspace = "default",
    }
    eq(expected, result)
  end)

  it("When parsing a URL that doesn't contain a file path, the parser shall yield the url, expand the root path but avoid path", function()
    local result = require("jiejie.parsers").parse_url("jiejie://./.jj/default/rev/revision")
    local expected = {
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      scheme = "jiejie://",
      root = vim.fn.getcwd(),
      revision = "revision",
      workspace = "default",
    }
    eq(expected, result)
  end)

  it(
    "When parsing a URL that doesn't contain a file path but a trailing slash, the parser shall yield  the url, expand the root path but avoid path",
    function()
      local result = require("jiejie.parsers").parse_url("jiejie://./.jj/default/rev/revision/")
      local expected = {
        is_log = false,
        is_oplog = false,
        is_evolog = false,
        is_oprev = false,
        scheme = "jiejie://",
        root = vim.fn.getcwd(),
        revision = "revision",
        workspace = "default",
      }
      eq(expected, result)
    end
  )

  it("When parsing a URL that contains all required elements, the parser shall yield the url and expand the root path", function()
    local result = require("jiejie.parsers").parse_url("jiejie://./.jj/default/rev/revision/some/xy")
    local expected = {
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      scheme = "jiejie://",
      root = vim.fn.getcwd(),
      revision = "revision",
      path = "some/xy",
      workspace = "default",
    }
    eq(expected, result)
  end)

  it("When parsing a URL that contains a .jj directory in the path, the parser shall yield the url and expand the root path", function()
    local result = require("jiejie.parsers").parse_url("jiejie://./.jj/default/rev/revision/some/.jj/xy")
    local expected = {
      is_log = false,
      is_oplog = false,
      is_evolog = false,
      is_oprev = false,
      scheme = "jiejie://",
      root = vim.fn.getcwd(),
      revision = "revision",
      path = "some/.jj/xy",
      workspace = "default",
    }
    eq(expected, result)
  end)

  --
end)

describe("jiejie parse_hunk", function()
  --

  it("When parsing an empty string, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_hunk("", 23, 0)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a line that looks like a hunk but isn't, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_hunk("@@ ", 23, 0)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a line that looks like a hunk but isn't, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_hunk("@@ -55,9 +55,10 @", 23, 0)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a line that looks like a hunk but isn't, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_hunk("@ -55,9 +55,10 @@", 23, 0)
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a hunk, the parser shall yield the hunk", function()
    local result = require("jiejie.parsers").parse_hunk("@@ -55,9 +55,10 @@", 23, 0)
    local expected = {
      start_line = 55,
      start_lines = 9,
      end_line = 55,
      end_lines = 10,
      linenr = 23,
      cursor_offset = 0,
    }
    eq(expected, result)
  end)

  it("When parsing a hunk with trailing context, the parser shall yield the hunk", function()
    local result = require("jiejie.parsers").parse_hunk("@@ -12,4 +15,6 @@ local function foo()", 42, 3)
    eq({
      start_line = 12,
      start_lines = 4,
      end_line = 15,
      end_lines = 6,
      linenr = 42,
      cursor_offset = 3,
    }, result)
  end)

  it("When parsing a hunk with zero counts, the parser shall yield zero line counts", function()
    eq({
      start_line = 0,
      start_lines = 0,
      end_line = 1,
      end_lines = 5,
      linenr = 10,
      cursor_offset = 0,
    }, require("jiejie.parsers").parse_hunk("@@ -0,0 +1,5 @@", 10, 0))
    eq({
      start_line = 1,
      start_lines = 3,
      end_line = 0,
      end_lines = 0,
      linenr = 11,
      cursor_offset = 0,
    }, require("jiejie.parsers").parse_hunk("@@ -1,3 +0,0 @@", 11, 0))
  end)

  it("When parsing single-line hunks with omitted counts, the parser shall default count to 1", function()
    local parsers = require("jiejie.parsers")
    eq({
      start_line = 0,
      start_lines = 0,
      end_line = 1,
      end_lines = 1,
      linenr = 5,
      cursor_offset = 0,
    }, parsers.parse_hunk("@@ -0,0 +1 @@", 5, 0))
    eq({
      start_line = 1,
      start_lines = 1,
      end_line = 0,
      end_lines = 0,
      linenr = 6,
      cursor_offset = 0,
    }, parsers.parse_hunk("@@ -1 +0,0 @@", 6, 0))
    eq({
      start_line = 10,
      start_lines = 1,
      end_line = 20,
      end_lines = 1,
      linenr = 7,
      cursor_offset = 2,
    }, parsers.parse_hunk("@@ -10 +20 @@ function bar()", 7, 2))
  end)

  it("When parsing malformed hunk headers, the parser shall yield nil", function()
    local parsers = require("jiejie.parsers")
    eq(nil, parsers.parse_hunk(" @@ -55,9 +55,10 @@", 23, 0))
    eq(nil, parsers.parse_hunk("@@ -55,9 55,10 @@", 23, 0))
    eq(nil, parsers.parse_hunk("@@ -a,b +c,d @@", 23, 0))
  end)

  --
end)

describe("jiejie parse_bookmark_or_tag", function()
  --

  it("When parsing an empty string, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_bookmark_or_tag("")
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a bookmark without all separators, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_bookmark_or_tag("main†false‡true")
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a bookmark without a name, the parser shall yield nil", function()
    local result = require("jiejie.parsers").parse_bookmark_or_tag("†false‡true⌠")
    local expected = nil
    eq(expected, result)
  end)

  it("When parsing a bookmark without a remote, the parser shall yield the object", function()
    local result = require("jiejie.parsers").parse_bookmark_or_tag("main†false‡true⌠⌡∫∬∮")
    local expected = {
      name = "main",
      tracked = false,
      present = true,
    }
    eq(expected, result)
  end)

  it("When parsing a bookmark with a remote, the parser shall yield the object", function()
    local result = require("jiejie.parsers").parse_bookmark_or_tag("main†false‡true⌠origin⌡id∫short_id∬description∮commit_id")
    local expected = {
      name = "main",
      tracked = false,
      present = true,
      remote = "origin",
      id = "id",
      id_short = "short_id",
      description_first_line = "description",
      commit_id = "commit_id",
    }
    eq(expected, result)
  end)

  --
end)

describe("jiejie workspace busy lock", function()
  --

  it("Should prevent parallel commands per workspace, set busy on workspace log buffers, and allow other workspaces", function()
    local context = require("jiejie.context")
    local system = require("jiejie.system")
    context.setup()

    local ws_a = vim.fn.getcwd()
    local ws_b = "/tmp"
    local buf_a1 = vim.api.nvim_create_buf(false, true)
    local buf_a2 = vim.api.nvim_create_buf(false, true)
    local buf_b1 = vim.api.nvim_create_buf(false, true)
    context.setup_buffer({ root = ws_a, buf = buf_a1 })
    context.setup_buffer({ root = ws_a, buf = buf_a2 })
    context.setup_buffer({ root = ws_b, buf = buf_b1 })

    local orig_notify = vim.notify
    local warnings = {}
    ---@diagnostic disable-next-line: duplicate-set-field rewriting notify for tests
    vim.notify = function(msg, level)
      if level == vim.log.levels.WARN then
        table.insert(warnings, msg)
      end
    end

    local done_a = false
    local handle_a = system.exec({ root = ws_a, buf = buf_a1 }, "sleep", {
      args = { "0.2" },
      on_exit = function()
        done_a = true
      end,
      set_busy_lock = true,
    })

    eq(true, handle_a ~= nil)
    eq(true, context.is_busy(ws_a))
    eq(false, context.is_busy(ws_b))
    if vim.fn.exists("+busy") == 1 then
      eq(1, vim.bo[buf_a1].busy)
      eq(1, vim.bo[buf_a2].busy)
      eq(0, vim.bo[buf_b1].busy)
    end

    -- Parallel command in workspace A is ignored with a warning
    local blocked = system.exec({ root = ws_a, buf = buf_a2 }, "echo", { args = { "ignored" } })
    eq(nil, blocked)
    vim.wait(100, function()
      return #warnings > 0
    end)
    eq(1, #warnings)

    -- Command in workspace B runs without interference
    local res_b = system.exec({ root = ws_b, buf = buf_b1 }, "echo", { args = { "ok_b" } })
    eq(0, res_b and res_b.code or -1)
    eq("ok_b", vim.trim(res_b and res_b.stdout or ""))

    -- Wait for workspace A command to finish
    vim.wait(2000, function()
      return done_a
    end)
    vim.wait(100, function()
      return vim.fn.exists("+busy") == 0 or vim.bo[buf_a1].busy == 0
    end)
    eq(false, context.is_busy(ws_a))
    if vim.fn.exists("+busy") == 1 then
      eq(0, vim.bo[buf_a1].busy)
      eq(0, vim.bo[buf_a2].busy)
    end

    vim.notify = orig_notify
    vim.api.nvim_buf_delete(buf_a1, { force = true })
    vim.api.nvim_buf_delete(buf_a2, { force = true })
    vim.api.nvim_buf_delete(buf_b1, { force = true })
  end)

  --
end)

describe("jiejie parse_workspace", function()
  --

  it("When parsing an empty or invalid line, the parser shall yield nil", function()
    eq(nil, require("jiejie.parsers").parse_workspace(""))
    eq(nil, require("jiejie.parsers").parse_workspace("invalid line"))
    eq(nil, require("jiejie.parsers").parse_workspace("   †abc‡desc⌠/tmp/repo"))
  end)

  it("When parsing a workspace line with change id, description, and root, the parser shall yield the workspace", function()
    local result = require("jiejie.parsers").parse_workspace("default†qpv‡feat: add workspaces⌠/tmp/repo")
    eq({
      name = "default",
      id_short = "qpv",
      description_first_line = "feat: add workspaces",
      root = "/tmp/repo",
    }, result)
  end)

  it("When parsing a workspace line without description, the parser shall yield the workspace with nil description", function()
    local result = require("jiejie.parsers").parse_workspace("feature-ws†xyz‡⌠/tmp/feature-ws")
    eq({
      name = "feature-ws",
      id_short = "xyz",
      description_first_line = nil,
      root = "/tmp/feature-ws",
    }, result)
  end)

  --
end)

describe("jiejie parse_annotate_line", function()
  --

  it("When parsing an empty or invalid line, the parser shall yield nil", function()
    eq(nil, require("jiejie.parsers").parse_annotate_line(""))
    eq(nil, require("jiejie.parsers").parse_annotate_line("not enough\tfields"))
    eq(nil, require("jiejie.parsers").parse_annotate_line("qpvuntsm\tfullid\tcommitid\talice\t2025-01-15 10:23\tnotanumber"))
  end)

  it("When parsing a valid annotate line, the parser shall yield structured fields", function()
    local line = "qpvuntsm\tqpvuntsmwlqtqwvquzzspxuznxutuynt\t230dd059e1b059aefc0da06a2e5a7dbf22362f22\talice\t2025-01-15 10:23\t42"
    local result = require("jiejie.parsers").parse_annotate_line(line)
    eq({
      id_short = "qpvuntsm",
      id = "qpvuntsmwlqtqwvquzzspxuznxutuynt",
      commit_id = "230dd059e1b059aefc0da06a2e5a7dbf22362f22",
      author = "alice",
      date = "2025-01-15 10:23",
      line_number = 42,
    }, result)
  end)

  it("When formatting annotate lines, columns shall be aligned and long authors truncated", function()
    local annotate = require("jiejie.annotate")
    local lines, max_width = annotate.format_lines({
      {
        id_short = "qpvuntsm",
        id = "qpvuntsmwlqtqwvquzzspxuznxutuynt",
        commit_id = "aaa",
        author = "alice",
        date = "2025-01-15 10:23",
        line_number = 1,
      },
      {
        id_short = "kntqzsqt",
        id = "kntqzsqtqwvquzzspxuznxutuyntaaaa",
        commit_id = "bbb",
        author = "verylongauthorname",
        date = "2025-01-16 14:05",
        line_number = 12,
      },
    })
    eq({
      "qpvuntsm alice        2025-01-15 10:23  1",
      "kntqzsqt verylongaut… 2025-01-16 14:05 12",
    }, lines)
    eq(41, max_width)
  end)

  --
end)

describe("jiejie Jread", function()
  local api = require("jiejie.api")
  local commands = require("jiejie.commands")
  local jujutsu = require("jiejie.jujutsu")
  local context = require("jiejie.context")

  it("object_read replaces buffer contents, inserts at line, and replaces range", function()
    local orig_cli = jujutsu.cli
    local calls = {}
    jujutsu.cli = function(_, cmd, opts)
      table.insert(calls, { cmd = cmd, args = opts.args })
      return { code = 0, stdout = "alpha\nbeta\n", stderr = "" }
    end

    local buf = vim.api.nvim_create_buf(false, false)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "one", "two", "three" })

    local ok = api.object_read({ root = "/tmp/repo" }, "src/file.lua", api.construct_dummy_change("@-"), { buf = buf })
    eq(true, ok)
    eq({ "alpha", "beta" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    eq(true, vim.bo[buf].modified)
    eq({ { cmd = "file", args = { "show", "-r", "@-", "src/file.lua" } } }, calls)

    -- Insert at line 0
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "one", "two" })
    api.object_read({ root = "/tmp/repo" }, "src/file.lua", api.construct_dummy_change("main"), {
      buf = buf,
      start_line = 0,
      end_line = 0,
    })
    eq({ "alpha", "beta", "one", "two" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))

    -- Replace range (lines 2..3, 1-indexed -> start=1, end=3)
    api.object_read({ root = "/tmp/repo" }, "src/file.lua", api.construct_dummy_change("main"), {
      buf = buf,
      start_line = 1,
      end_line = 3,
    })
    eq({ "alpha", "alpha", "beta", "two" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))

    vim.api.nvim_buf_delete(buf, { force = true })
    jujutsu.cli = orig_cli
  end)

  it("Jread defaults to @- with no args and supports revision:file objects and ranges", function()
    local orig_cli = jujutsu.cli
    local orig_get_root = jujutsu.get_root
    local orig_get_context = context.get_context
    local calls = {}

    jujutsu.get_root = function()
      return "/tmp/repo"
    end
    context.get_context = function(root)
      return { root = root or "/tmp/repo" }
    end
    jujutsu.cli = function(_, cmd, opts)
      table.insert(calls, { cmd = cmd, args = opts.args })
      return { code = 0, stdout = "restored1\nrestored2\n", stderr = "" }
    end

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_name(buf, "/tmp/repo/src/app.lua")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "dirty1", "dirty2", "dirty3" })

    -- :Jread (no args)
    commands.Jread({ fargs = {}, range = 0, line1 = 1, line2 = 1 })
    eq({ "restored1", "restored2" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    eq({ cmd = "file", args = { "show", "-r", "@-", "src/app.lua" } }, calls[1])

    -- :0Jread main:other.lua
    commands.Jread({ fargs = { "main:other.lua" }, range = 1, line1 = 0, line2 = 0 })
    eq({ "restored1", "restored2", "restored1", "restored2" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    eq({ cmd = "file", args = { "show", "-r", "main", "other.lua" } }, calls[2])

    -- :2,3Jread @
    commands.Jread({ fargs = { "@" }, range = 2, line1 = 2, line2 = 3 })
    eq({ "restored1", "restored1", "restored2", "restored2" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    eq({ cmd = "file", args = { "show", "-r", "@", "src/app.lua" } }, calls[3])

    vim.api.nvim_buf_delete(buf, { force = true })
    jujutsu.cli = orig_cli
    jujutsu.get_root = orig_get_root
    context.get_context = orig_get_context
  end)

  --
end)

describe("jiejie browse", function()
  local browse = require("jiejie.browse")
  local jujutsu = require("jiejie.jujutsu")
  local context = require("jiejie.context")
  local commands = require("jiejie.commands")

  it("parses SSH, SCP, and HTTPS remote URLs into normalized HTTPS URLs", function()
    eq("https://github.com/example/repo", browse.parse_remote_url("git@github.com:example/repo.git").url)
    eq("https://github.com/example/repo", browse.parse_remote_url("https://github.com/example/repo").url)
    eq("https://github.com/example/repo", browse.parse_remote_url("ssh://user@github.com:1234/example/repo").url)
    eq("https://cloud.gitea.com/example/repo", browse.parse_remote_url("ssh://user:password@cloud.gitea.com:1234/example/repo").url)
    eq("https://gitlab.com/group/subgroup/repo", browse.parse_remote_url("git@gitlab.com:group/subgroup/repo.git").url)
    eq("https://dev.azure.com/ORG/PROJECT/repo", browse.parse_remote_url("git@ssh.dev.azure.com:v3/ORG/PROJECT/repo").url)
    eq("https://dev.azure.com/ORG/PROJECT/_git/repo", browse.parse_remote_url("https://user@dev.azure.com/ORG/PROJECT/_git/repo").url)
    eq("https://git.sr.ht/~example/repo", browse.parse_remote_url("git@git.sr.ht:~example/repo").url)
  end)

  it("builds GitHub URLs for root, file, directory, commit, and line ranges", function()
    local remote = "git@github.com:example/repo.git"
    eq("https://github.com/example/repo/tree/main", browse.build_url({ remote_url = remote, ref = "main" }))
    eq("https://github.com/example/repo/blob/main/lua/jiejie.lua", browse.build_url({ remote_url = remote, ref = "main", path = "lua/jiejie.lua" }))
    eq(
      "https://github.com/example/repo/blob/main/lua/jiejie.lua#L23",
      browse.build_url({ remote_url = remote, ref = "main", path = "lua/jiejie.lua", line1 = 23 })
    )
    eq(
      "https://github.com/example/repo/blob/main/lua/jiejie.lua#L10-L20",
      browse.build_url({ remote_url = remote, ref = "main", path = "lua/jiejie.lua", line1 = 10, line2 = 20 })
    )
    eq("https://github.com/example/repo/tree/main/lua", browse.build_url({ remote_url = remote, ref = "main", path = "lua", is_dir = true, line1 = 5 }))
    eq("https://github.com/example/repo/commit/deadbeef", browse.build_url({ remote_url = remote, ref = "deadbeef", ref_type = "commit", commit_view = true }))
  end)

  it("builds GitLab URLs for root, file, directory, commit, and line ranges", function()
    local remote = "git@gitlab.com:group/repo.git"
    eq("https://gitlab.com/group/repo/-/tree/main", browse.build_url({ remote_url = remote, ref = "main" }))
    eq("https://gitlab.com/group/repo/-/blob/main/README.md", browse.build_url({ remote_url = remote, ref = "main", path = "README.md" }))
    eq("https://gitlab.com/group/repo/-/blob/main/README.md#L15", browse.build_url({ remote_url = remote, ref = "main", path = "README.md", line1 = 15 }))
    eq(
      "https://gitlab.com/group/repo/-/blob/main/README.md#L15-25",
      browse.build_url({ remote_url = remote, ref = "main", path = "README.md", line1 = 15, line2 = 25 })
    )
    eq("https://gitlab.com/group/repo/-/tree/main/docs", browse.build_url({ remote_url = remote, ref = "main", path = "docs", is_dir = true, line1 = 5 }))
    eq("https://gitlab.com/group/repo/-/commit/deadbeef", browse.build_url({ remote_url = remote, ref = "deadbeef", ref_type = "commit", commit_view = true }))
  end)

  it("builds Gitea and Forgejo URLs for branches, commits, files, and line ranges", function()
    local gitea = "https://cloud.gitea.com/example/repo"
    eq("https://cloud.gitea.com/example/repo/src/branch/main", browse.build_url({ remote_url = gitea, ref = "main" }))
    eq("https://cloud.gitea.com/example/repo/src/branch/main/src/init.lua", browse.build_url({ remote_url = gitea, ref = "main", path = "src/init.lua" }))
    eq(
      "https://cloud.gitea.com/example/repo/src/branch/main/src/init.lua#L10-L20",
      browse.build_url({ remote_url = gitea, ref = "main", path = "src/init.lua", line1 = 10, line2 = 20 })
    )
    eq(
      "https://cloud.gitea.com/example/repo/src/commit/abc123/src/init.lua",
      browse.build_url({ remote_url = gitea, ref = "abc123", ref_type = "commit", path = "src/init.lua" })
    )
    eq("https://cloud.gitea.com/example/repo/commit/abc123", browse.build_url({ remote_url = gitea, ref = "abc123", ref_type = "commit", commit_view = true }))

    local forgejo = "https://codeberg.org/example/repo"
    eq("https://codeberg.org/example/repo/src/branch/main", browse.build_url({ remote_url = forgejo, ref = "main" }))
    eq("https://codeberg.org/example/repo/src/branch/main/huburl#L23", browse.build_url({ remote_url = forgejo, ref = "main", path = "huburl", line1 = 23 }))
    eq(
      "https://codeberg.org/example/repo/src/commit/abc123/huburl",
      browse.build_url({ remote_url = forgejo, ref = "abc123", ref_type = "commit", path = "huburl" })
    )
  end)

  it("builds Azure DevOps URLs for SSH/HTTPS, branches, commits, paths, and lines", function()
    local azure_ssh = "git@ssh.dev.azure.com:v3/ORG/PROJECT/repo"
    eq("https://dev.azure.com/ORG/PROJECT/_git/repo?version=GBmain", browse.build_url({ remote_url = azure_ssh, ref = "main" }))

    local azure_https = "https://user@dev.azure.com/ORG/PROJECT/_git/repo"
    eq("https://dev.azure.com/ORG/PROJECT/_git/repo?version=GBmain", browse.build_url({ remote_url = azure_https, ref = "main" }))
    eq(
      "https://dev.azure.com/ORG/PROJECT/_git/repo?version=GBmain&path=src%2Fmain.lua",
      browse.build_url({ remote_url = azure_https, ref = "main", path = "src/main.lua" })
    )
    eq(
      "https://dev.azure.com/ORG/PROJECT/_git/repo?version=GBmain&path=src%2Fmain.lua&line=10&lineEnd=21&lineStartColumn=1&lineEndColumn=1",
      browse.build_url({ remote_url = azure_https, ref = "main", path = "src/main.lua", line1 = 10, line2 = 20 })
    )
    eq(
      "https://dev.azure.com/ORG/PROJECT/_git/repo?version=GCdeadbeef&path=src%2Fmain.lua",
      browse.build_url({ remote_url = azure_https, ref = "deadbeef", ref_type = "commit", path = "src/main.lua" })
    )
    eq(
      "https://dev.azure.com/ORG/PROJECT/_git/repo/commit/deadbeef",
      browse.build_url({ remote_url = azure_https, ref = "deadbeef", ref_type = "commit", commit_view = true })
    )
  end)

  it("builds SourceHut URLs and supports custom hub hostnames", function()
    local srht = "git@git.sr.ht:~example/repo"
    eq("https://git.sr.ht/~example/repo/tree/main?view-source=", browse.build_url({ remote_url = srht, ref = "main" }))
    eq("https://git.sr.ht/~example/repo/tree/main/huburl?view-source=#L23", browse.build_url({ remote_url = srht, ref = "main", path = "huburl", line1 = 23 }))

    local self_hosted_gitea = "git@git.mycompany.com:team/project.git"
    eq(
      "https://git.mycompany.com/team/project/src/branch/main/file.lua#L5",
      browse.build_url({
        remote_url = self_hosted_gitea,
        ref = "main",
        path = "file.lua",
        line1 = 5,
        hubs = { gitea = { "git.mycompany.com" } },
      })
    )
  end)

  it("Jbrowse opens URL or copies with bang, including line ranges", function()
    local orig_cli = jujutsu.cli
    local orig_get_root = jujutsu.get_root
    local orig_get_context = context.get_context
    local orig_ui_open = vim.ui.open
    local orig_notify = vim.notify
    local opened = {}

    jujutsu.get_root = function()
      return "/tmp/repo"
    end
    context.get_context = function(root)
      return { root = root or "/tmp/repo" }
    end
    vim.ui.open = function(url)
      table.insert(opened, url)
    end
    vim.notify = function() end

    jujutsu.cli = function(_, cmd, opts)
      if cmd == "git" and opts.args[1] == "remote" then
        return { code = 0, stdout = "origin git@github.com:example/repo.git\n", stderr = "" }
      elseif cmd == "log" and opts.args[3] == "heads(::@ & bookmarks())" then
        return { code = 0, stdout = "origin\tmain\n", stderr = "" }
      elseif cmd == "log" and opts.args[3] == "@-" then
        return { code = 0, stdout = "0123456789abcdef0123456789abcdef01234567\t\n", stderr = "" }
      end
      return { code = 0, stdout = "", stderr = "" }
    end

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_name(buf, "/tmp/repo/lua/app.lua")

    commands.Jbrowse({ fargs = {}, range = 0, line1 = 1, line2 = 1, bang = false })
    eq("https://github.com/example/repo/blob/main/lua/app.lua", opened[1])

    commands.Jbrowse({ fargs = {}, range = 2, line1 = 12, line2 = 18, bang = true })
    eq("https://github.com/example/repo/blob/main/lua/app.lua#L12-L18", vim.fn.getreg('"'))
    eq(1, #opened)

    commands.Jbrowse({ fargs = { "@-:%" }, range = 0, line1 = 1, line2 = 1, bang = false })
    eq("https://github.com/example/repo/blob/0123456789abcdef0123456789abcdef01234567/lua/app.lua", opened[2])

    vim.api.nvim_buf_delete(buf, { force = true })
    jujutsu.cli = orig_cli
    jujutsu.get_root = orig_get_root
    context.get_context = orig_get_context
    vim.ui.open = orig_ui_open
    vim.notify = orig_notify
  end)

  it("builds PR URLs for GitHub, GitLab, Gitea, and Forgejo and validates errors", function()
    -- GitHub cross-fork and same-repo
    eq(
      "https://github.com/example/upstream-repo/compare/main...example:repo:feature",
      browse.build_pr_url({
        remote_url = "git@github.com:example/repo.git",
        branch = "feature",
        upstream_url = "https://github.com/example/upstream-repo",
      })
    )
    eq(
      "https://github.com/example/repo/compare/develop...example:repo:feat/1",
      browse.build_pr_url({
        remote_url = "https://github.com/example/repo",
        branch = "feat/1",
        target_branch = "develop",
      })
    )

    -- Gitea / Forgejo
    eq(
      "https://cloud.gitea.com/example/upstream-repo/compare/main...example/repo:feature",
      browse.build_pr_url({
        remote_url = "https://cloud.gitea.com/example/repo",
        branch = "feature",
        upstream_url = "https://cloud.gitea.com/example/upstream-repo",
      })
    )
    eq(
      "https://codeberg.org/example/upstream-repo/compare/main...example/repo:feature",
      browse.build_pr_url({
        remote_url = "https://codeberg.org/example/repo",
        branch = "feature",
        upstream_url = "https://codeberg.org/example/upstream-repo",
      })
    )

    -- GitLab
    eq(
      "https://gitlab.com/example/repo/-/merge_requests/new?merge_request%5Bsource_branch%5D=feature&merge_request%5Btarget_branch%5D=main",
      browse.build_pr_url({
        remote_url = "git@gitlab.com:example/repo.git",
        branch = "feature",
      })
    )
    assert.has_error(function()
      browse.build_pr_url({
        remote_url = "https://gitlab.com/example/repo",
        branch = "feature",
        upstream_url = "https://gitlab.com/other/upstream-repo",
      })
    end)

    -- Error on different hosts, same repo+branch, Azure, SourceHut
    assert.has_error(function()
      browse.build_pr_url({
        remote_url = "https://github.com/example/repo",
        branch = "feature",
        upstream_url = "https://gitlab.com/example/upstream-repo",
      })
    end)
    assert.has_error(function()
      browse.build_pr_url({
        remote_url = "https://github.com/example/repo",
        branch = "main",
      })
    end)
    assert.has_error(function()
      browse.build_pr_url({
        remote_url = "https://user@dev.azure.com/ORG/PROJECT/_git/repo",
        branch = "feature",
      })
    end)
    assert.has_error(function()
      browse.build_pr_url({
        remote_url = "git@git.sr.ht:~example/repo",
        branch = "feature",
      })
    end)
  end)

  it("computes forge PR refspecs and validates PR IDs", function()
    eq("refs/pull/42/head", browse.get_pr_ref(browse.HUB.GITHUB, 42))
    eq("refs/pull/42/head", browse.get_pr_ref(browse.HUB.GITEA, "#42"))
    eq("refs/pull/42/head", browse.get_pr_ref(browse.HUB.FORGEJO, "42"))
    eq("refs/merge-requests/99/head", browse.get_pr_ref(browse.HUB.GITLAB, "99"))
    eq("refs/pull/7/merge", browse.get_pr_ref(browse.HUB.AZURE, "7"))
    assert.has_error(function()
      browse.get_pr_ref(browse.HUB.SRHT, "1")
    end)
    assert.has_error(function()
      browse.get_pr_ref(browse.HUB.GITHUB, "abc")
    end)
  end)

  it("Jpr opens new PR URL, copies with bang, and checks out PR by ID", function()
    local system = require("jiejie.system")
    local api = require("jiejie.api")
    local orig_cli = jujutsu.cli
    local orig_get_root = jujutsu.get_root
    local orig_get_context = context.get_context
    local orig_sys_exec = system.exec
    local orig_api_cli = api.cli
    local orig_ui_open = vim.ui.open
    local orig_notify = vim.notify
    local opened = {}
    local exec_calls = {}
    local api_calls = {}

    jujutsu.get_root = function()
      return "/tmp/repo"
    end
    context.get_context = function(root)
      return { root = root or "/tmp/repo" }
    end
    vim.ui.open = function(url)
      table.insert(opened, url)
    end
    vim.notify = function() end

    jujutsu.cli = function(_, cmd, opts)
      if cmd == "git" and opts.args[1] == "remote" then
        return {
          code = 0,
          stdout = "origin git@github.com:fork/repo.git\nupstream https://github.com/org/repo.git\n",
          stderr = "",
        }
      elseif cmd == "git" and opts.args[1] == "root" then
        return { code = 0, stdout = "/tmp/repo/.git\n", stderr = "" }
      elseif cmd == "git" and opts.args[1] == "import" then
        if opts.on_exit then
          opts.on_exit({ code = 0, stdout = "", stderr = "" })
        end
        return { code = 0, stdout = "", stderr = "" }
      elseif cmd == "log" and opts.args[3] == "heads(::@ & bookmarks())" then
        return { code = 0, stdout = "origin\tfeat/pr\n", stderr = "" }
      elseif cmd == "log" and opts.args[3] == "trunk()" then
        return { code = 0, stdout = "main\n", stderr = "" }
      end
      return { code = 0, stdout = "", stderr = "" }
    end

    system.exec = function(_, cmd, opts)
      table.insert(exec_calls, { cmd = cmd, args = opts.args })
      if opts.on_exit then
        opts.on_exit({ code = 0, stdout = "", stderr = "" })
      end
      return {}
    end

    api.cli = function(_, cmd, opts)
      table.insert(api_calls, { cmd = cmd, args = opts.args })
      if opts.on_exit then
        opts.on_exit()
      end
      return {}
    end

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_name(buf, "/tmp/repo/lua/app.lua")

    commands.Jpr({ fargs = {}, bang = false })
    eq("https://github.com/org/repo/compare/main...fork:repo:feat/pr", opened[1])

    commands.Jpr({ fargs = {}, bang = true })
    eq("https://github.com/org/repo/compare/main...fork:repo:feat/pr", vim.fn.getreg('"'))
    eq(1, #opened)

    commands.Jpr({ fargs = { "checkout", "123" }, bang = false })
    vim.wait(50, function()
      return #api_calls >= 1
    end)
    eq("git", exec_calls[1].cmd)
    eq({ "--git-dir", "/tmp/repo/.git", "fetch", "upstream", "+refs/pull/123/head:refs/heads/pr/123" }, exec_calls[1].args)
    eq("new", api_calls[1].cmd)
    eq({ "pr/123" }, api_calls[1].args)

    commands.Jpr({ fargs = { "#456", "origin" }, bang = true })
    vim.wait(50, function()
      return #api_calls >= 2
    end)
    eq({ "--git-dir", "/tmp/repo/.git", "fetch", "origin", "+refs/pull/456/head:refs/heads/pr/456" }, exec_calls[2].args)
    eq("edit", api_calls[2].cmd)
    eq({ "pr/456" }, api_calls[2].args)

    vim.api.nvim_buf_delete(buf, { force = true })
    jujutsu.cli = orig_cli
    jujutsu.get_root = orig_get_root
    context.get_context = orig_get_context
    system.exec = orig_sys_exec
    api.cli = orig_api_cli
    vim.ui.open = orig_ui_open
    vim.notify = orig_notify
  end)
end)

describe("jiejie bug fixes", function()
  it("parse_hunk supports single-line hunks with omitted count", function()
    local parsers = require("jiejie.parsers")
    eq({
      start_line = 1,
      start_lines = 1,
      end_line = 1,
      end_lines = 2,
      linenr = 10,
      cursor_offset = 0,
    }, parsers.parse_hunk("@@ -1 +1,2 @@", 10, 0))
    eq({
      start_line = 5,
      start_lines = 3,
      end_line = 8,
      end_lines = 1,
      linenr = 12,
      cursor_offset = 2,
    }, parsers.parse_hunk("@@ -5,3 +8 @@", 12, 2))
    eq({
      start_line = 1,
      start_lines = 1,
      end_line = 1,
      end_lines = 1,
      linenr = 1,
      cursor_offset = 0,
    }, parsers.parse_hunk("@@ -1 +1 @@", 1, 0))
  end)

  it("system.exec respects error_on_failure = false", function()
    local system = require("jiejie.system")
    local out = system.exec({ root = "/tmp" }, "false", { error_on_failure = false })
    assert.is_not_nil(out)
    eq(1, out.code)
  end)

  it("log_dirty_check.dirty_clear clears only the specified flag", function()
    local dirty = require("jiejie.log_dirty_check")
    local buf = vim.api.nvim_create_buf(false, true)
    vim.b[buf].jiejie_dirty = bit.bor(dirty.DIRTY_CONTENT, dirty.DIRTY_CURSOR, dirty.DIRTY_WORKSPACE)
    vim.b[buf].jiejie_dirty_cursor = { 3, 4 }

    dirty.dirty_clear(buf, dirty.DIRTY_WORKSPACE)
    eq(bit.bor(dirty.DIRTY_CONTENT, dirty.DIRTY_CURSOR), vim.b[buf].jiejie_dirty)
    eq({ 3, 4 }, vim.b[buf].jiejie_dirty_cursor)

    dirty.dirty_clear(buf, dirty.DIRTY_CURSOR)
    eq(dirty.DIRTY_CONTENT, vim.b[buf].jiejie_dirty)
    assert.is_true(vim.b[buf].jiejie_dirty_cursor == nil or vim.b[buf].jiejie_dirty_cursor == vim.NIL)

    dirty.dirty_clear(buf)
    eq(0, vim.b[buf].jiejie_dirty)
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("log_view.setup_buffer preserves active jiejie_log_view", function()
    local log_view = require("jiejie.log_view")
    local buf = vim.api.nvim_create_buf(false, true)
    vim.b[buf].jiejie_log_view = 3
    log_view.setup_buffer({ root = "/tmp", buf = buf })
    eq(3, vim.b[buf].jiejie_log_view)

    local buf2 = vim.api.nvim_create_buf(false, true)
    log_view.setup_buffer({ root = "/tmp", buf = buf2 })
    eq(log_view.LOG_DEFAULT_VIEW, vim.b[buf2].jiejie_log_view)

    vim.api.nvim_buf_delete(buf, { force = true })
    vim.api.nvim_buf_delete(buf2, { force = true })
  end)

  it("buffer.buf_set_lines restores readonly and modifiable correctly", function()
    local buffer = require("jiejie.buffer")
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].modifiable = false
    vim.bo[buf].readonly = true

    buffer.buf_set_lines({ root = "/tmp", buf = buf }, { "hello" }, 0, -1)
    eq(false, vim.bo[buf].modifiable)
    eq(true, vim.bo[buf].readonly)
    eq({ "hello" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))

    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("api.CHANGE_STATUS is not overwritten by OPERATION_CHANGE_STATUS", function()
    local api = require("jiejie.api")
    eq("◆", api.CHANGE_STATUS.IMMUTABLE)
    eq("○", api.OPERATION_CHANGE_STATUS.HEAD)
  end)

  it("api.reload_or_error does not fall through when err_continue and err_notify are false", function()
    local api = require("jiejie.api")
    local called = false
    local cb = api.reload_or_error({ root = "/tmp" }, "status", {
      err_continue = false,
      err_notify = false,
      on_exit = function()
        called = true
      end,
    })
    cb({ code = 1, stdout = "", stderr = "err" })
    vim.wait(30, function()
      return called
    end)
    eq(false, called)
  end)

  it("jujutsu.ignore_immutable appends --ignore-immutable when force is true", function()
    local jujutsu = require("jiejie.jujutsu")
    eq({ "log" }, jujutsu.ignore_immutable({ "log" }, { force = false }))
    eq({ "log", "--ignore-immutable" }, jujutsu.ignore_immutable({ "log" }, { force = true }))
  end)

  it("oplog and evolog navigation mappings {, }, [[, ]], (, ) jump between entries", function()
    local oplog_maps = require("jiejie.oplog_buffer_mappings")
    local evolog_maps = require("jiejie.evolog_buffer_mappings")

    local function find_map(nmaps, key)
      for _, m in ipairs(nmaps) do
        if m.key == key then
          return m.fn
        end
      end
    end

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
      "Help: g?",
      "",
      "@  op1111111111 user@localhost 2026-01-01 12:00:00",
      "│  M file1.txt",
      "○  op2222222222 user@localhost 2026-01-01 11:00:00",
      "│  M file2.txt",
    })
    local ctx = { root = "/tmp", buf = buf }

    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    find_map(oplog_maps.nmaps, "}")({ ctx = ctx })
    eq(5, vim.api.nvim_win_get_cursor(0)[1])

    find_map(oplog_maps.nmaps, "{")({ ctx = ctx })
    eq(3, vim.api.nvim_win_get_cursor(0)[1])

    find_map(oplog_maps.nmaps, ")")({ ctx = ctx })
    eq(4, vim.api.nvim_win_get_cursor(0)[1])

    find_map(oplog_maps.nmaps, "[[")({ ctx = ctx })
    eq(3, vim.api.nvim_win_get_cursor(0)[1])

    find_map(oplog_maps.nmaps, "]]")({ ctx = ctx })
    eq(5, vim.api.nvim_win_get_cursor(0)[1])

    find_map(oplog_maps.nmaps, "(")({ ctx = ctx })
    eq(4, vim.api.nvim_win_get_cursor(0)[1])

    vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
      "Help: g?",
      "",
      "@  ev1111111111/1 user@localhost 2026-01-01 12:00:00 abc123",
      "│  M file1.txt",
      "○  ev1111111111/0 user@localhost 2026-01-01 11:00:00 def456",
    })
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    find_map(evolog_maps.nmaps, "}")({ ctx = ctx })
    eq(5, vim.api.nvim_win_get_cursor(0)[1])

    find_map(evolog_maps.nmaps, "{")({ ctx = ctx })
    eq(3, vim.api.nvim_win_get_cursor(0)[1])

    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("api.toggle_diff fetches all commit diffs concurrently and inserts in reverse order", function()
    local api = require("jiejie.api")
    local jujutsu = require("jiejie.jujutsu")
    local log_diff = require("jiejie.log_diff")
    local orig_cli = jujutsu.cli

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
      "○  ab\t†‡test⌠⌡∫∬∭∮∴abcdefghijklmnopqrstuvwxyz012345∵test@localhost∶∷commit1∼∾1",
      "│  M a.txt",
      "│  M b.txt",
    })
    local ctx = { root = "/tmp", buf = buf }
    log_diff.setup_buffer(ctx)

    local cli_calls = 0
    jujutsu.cli = function(_, cmd, opts)
      cli_calls = cli_calls + 1
      local filename = opts.args[4]
      vim.defer_fn(function()
        opts.on_exit({
          code = 0,
          stdout = string.format("diff --git a/%s b/%s\n@@ -1 +1 @@\n-old %s\n+new %s\n", filename, filename, filename, filename),
          stderr = "",
        })
      end, filename == "a.txt" and 20 or 5)
      return {}
    end

    local change = { id = "abcdefghijklmnopqrstuvwxyz012345", id_short = "ab", linenr = 1 }
    api.toggle_diff(ctx, change)
    vim.wait(100, function()
      return vim.api.nvim_buf_line_count(buf) == 9
    end)

    eq(2, cli_calls)
    eq({
      "○  ab\t†‡test⌠⌡∫∬∭∮∴abcdefghijklmnopqrstuvwxyz012345∵test@localhost∶∷commit1∼∾1",
      "│  M a.txt",
      "@@ -1 +1 @@",
      "-old a.txt",
      "+new a.txt",
      "│  M b.txt",
      "@@ -1 +1 @@",
      "-old b.txt",
      "+new b.txt",
    }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))

    -- Toggling again hides both diffs
    api.toggle_diff(ctx, change)
    eq(3, vim.api.nvim_buf_line_count(buf))

    jujutsu.cli = orig_cli
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("config.resolve_mapping_keys supports remapping, multiple keys, disabling, and per-buffer precedence", function()
    local config = require("jiejie.config")
    local orig_mappings = vim.deepcopy(config.get().mappings)

    config.update({
      mappings = {
        ["q"] = "Q",
        ["R"] = false,
        log = {
          ["q"] = { "q", "Q" },
          ["<C-a>"] = "+",
        },
        oplog = {
          ["R"] = "r",
        },
      },
    })

    local eff, plugs = config.resolve_mapping_keys("log", "q")
    eq({ "q", "Q" }, eff)
    eq({ "q", "q" }, plugs)

    eff, plugs = config.resolve_mapping_keys("log", "<C-a>")
    eq({ "+" }, eff)
    eq({ "<C-a>" }, plugs)

    eff, plugs = config.resolve_mapping_keys("log", "R")
    eq({}, eff)
    eq({}, plugs)

    eff, plugs = config.resolve_mapping_keys("oplog", "q")
    eq({ "Q" }, eff)
    eq({ "q" }, plugs)

    eff, plugs = config.resolve_mapping_keys("oplog", "R")
    eq({ "r" }, eff)
    eq({ "R" }, plugs)

    config.update({ mappings = orig_mappings })
  end)

  it("Ctrl-c stops running background commands and clears busy lock", function()
    local system = require("jiejie.system")
    local context = require("jiejie.context")
    local mappings = require("jiejie.log_buffer_mappings")
    local orig_notify = vim.notify
    local notifications = {}
    vim.notify = function(msg, level)
      table.insert(notifications, { msg = msg, level = level })
    end

    local root = vim.fn.tempname()
    vim.fn.mkdir(root, "p")
    local exit_out = nil
    system.exec({ root = root }, "sleep", {
      args = { "10" },
      set_busy_lock = true,
      on_exit = function(out)
        exit_out = out
      end,
    })

    eq(true, context.is_busy_locked(root))
    mappings.fns.ctrl_c({ ctx = { root = root } })
    eq(false, context.is_busy_locked(root))

    vim.wait(200, function()
      return exit_out ~= nil
    end)
    assert.is_not_nil(exit_out)
    assert.is_true(exit_out.code ~= 0 or (exit_out.signal or 0) ~= 0)
    assert.is_true(#notifications >= 1)

    vim.fn.delete(root, "rf")
    vim.notify = orig_notify
  end)

  it("log_diff convenience diffget/diffput mappings transfer hunks between diff windows and clean up", function()
    local log_diff = require("jiejie.log_diff")
    vim.cmd("tabnew")
    local buf1 = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(buf1, 0, -1, false, { "line1", "ours", "line3" })
    vim.cmd("diffthis")
    log_diff.setup_diff_mappings(buf1)

    vim.cmd("rightbelow vsplit")
    local buf2 = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_win_set_buf(0, buf2)
    vim.api.nvim_buf_set_lines(buf2, 0, -1, false, { "line1", "theirs", "line3" })
    vim.cmd("diffthis")
    log_diff.setup_diff_mappings(buf2)

    -- Verify d2o / d2p mappings exist on buf1
    local maps = vim.api.nvim_buf_get_keymap(buf1, "n")
    local has_d2o, has_d2p = false, false
    for _, m in ipairs(maps) do
      if m.lhs == "d2o" then
        has_d2o = true
      elseif m.lhs == "d2p" then
        has_d2p = true
      end
    end
    eq(true, has_d2o)
    eq(true, has_d2p)

    -- Switch to window 1 (buf1) and diffget from diff window 2 (buf2)
    vim.cmd("wincmd h")
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    assert.is_true(log_diff.diff_transfer("diffget", 2))
    eq({ "line1", "theirs", "line3" }, vim.api.nvim_buf_get_lines(buf1, 0, -1, false))

    -- Modify buf1 and diffput to diff window 2 (buf2)
    vim.api.nvim_buf_set_lines(buf1, 1, 2, false, { "updated" })
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    assert.is_true(log_diff.diff_transfer("diffput", 2))
    eq({ "line1", "updated", "line3" }, vim.api.nvim_buf_get_lines(buf2, 0, -1, false))

    log_diff.cleanup_diff_mappings(buf1)
    maps = vim.api.nvim_buf_get_keymap(buf1, "n")
    has_d2o = false
    for _, m in ipairs(maps) do
      if m.lhs == "d2o" then
        has_d2o = true
      end
    end
    eq(false, has_d2o)

    vim.cmd("diffoff!")
    vim.cmd("tabclose!")
  end)

  it("ShellCmdPost marks log buffer dirty and triggers reload", function()
    local log = require("jiejie.log")
    local log_dirty_check = require("jiejie.log_dirty_check")
    local context = require("jiejie.context")
    local api = require("jiejie.api")

    local orig_reload = api.reload
    local reloaded = false
    api.reload = function(ctx, cb)
      reloaded = true
      if cb then
        cb(ctx)
      end
      return true
    end

    local root = vim.fn.tempname()
    vim.fn.mkdir(root, "p")
    local ctx = context.get_context(root)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype = "jiejie"
    vim.b[buf].jiejie_root = root
    ctx.buf = buf
    context.set_context(ctx)

    local group = vim.api.nvim_create_augroup("JiejieTestShellCmdPost", { clear = true })
    log.setup(group)
    log_dirty_check.setup()
    log_dirty_check.setup_buffer(ctx)

    vim.cmd("silent !true")
    vim.wait(100, function()
      return reloaded
    end)
    eq(true, reloaded)

    api.reload = orig_reload
    vim.api.nvim_del_augroup_by_id(group)
    context.remove_context(root)
    vim.api.nvim_buf_delete(buf, { force = true })
    vim.fn.delete(root, "rf")
  end)

  it("log.load preserves open diffs across reload with commit_id caching", function()
    local log = require("jiejie.log")
    local log_diff = require("jiejie.log_diff")
    local log_view = require("jiejie.log_view")
    local jujutsu = require("jiejie.jujutsu")
    local orig_cli = jujutsu.cli

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    local ctx = { root = "/tmp", buf = buf }
    log_view.setup_buffer(ctx)

    -- Seed two open diffs: c1/a.txt (unchanged commit_id) and c2/b.txt (modified commit_id), plus a removed file
    log_diff.set_expanded_list(buf, {
      {
        change_id = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        commit_id = "commitav1",
        filename = "a.txt",
        length = 2,
        lines = { "@@ -1 +1 @@", "+cached a" },
      },
      {
        change_id = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        commit_id = "commitbv1",
        filename = "b.txt",
        length = 2,
        lines = { "@@ -1 +1 @@", "+stale b" },
      },
      {
        change_id = "cccccccccccccccccccccccccccccccc",
        commit_id = "commitcv1",
        filename = "gone.txt",
        length = 2,
        lines = { "@@ -1 +1 @@", "+gone" },
      },
    })

    local diff_calls = {}
    jujutsu.cli = function(_, cmd, opts)
      if cmd == "log" then
        vim.defer_fn(function()
          opts.on_exit({
            code = 0,
            stdout = table.concat({
              "○  aa\t†‡first⌠⌡∫∬∭∮∴aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa∵test@localhost∶∷commitav1∼∾1",
              "│  M a.txt",
              "@  bb\t†‡second⌠⌡∫∬∭∮∴bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb∵test@localhost∶∷commitbv2∼ current working copy∾1",
              "│  M b.txt",
            }, "\n"),
            stderr = "",
          })
        end, 5)
        return {}
      elseif cmd == "operation" then
        vim.defer_fn(function()
          opts.on_exit({ code = 0, stdout = "abcd user describe\n", stderr = "" })
        end, 5)
        return {}
      elseif cmd == "diff" then
        table.insert(diff_calls, opts.args[4])
        vim.defer_fn(function()
          opts.on_exit({
            code = 0,
            stdout = "diff --git a/b.txt b/b.txt\n@@ -1 +1 @@\n+fresh b\n",
            stderr = "",
          })
        end, 5)
        return {}
      end
      return { code = 0, stdout = "", stderr = "" }
    end

    local done = false
    log.load(ctx, function()
      done = true
    end)
    vim.wait(200, function()
      return done
    end)
    eq(true, done)

    -- Only b.txt should have spawned jj diff; a.txt was served from commit_id cache
    eq({ "b.txt" }, diff_calls)

    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    local joined = table.concat(lines, "\n")
    assert.is_true(joined:find("+cached a", 1, true) ~= nil)
    assert.is_true(joined:find("+fresh b", 1, true) ~= nil)
    assert.is_true(joined:find("+stale b", 1, true) == nil)
    assert.is_true(joined:find("+gone", 1, true) == nil)

    -- Expanded state should contain only a.txt and b.txt
    eq(2, #vim.b[buf].jiejie_diff_expansion)

    -- Closing all diffs via g= / api.close_all_diffs removes all diff lines
    local api = require("jiejie.api")
    eq(2, api.close_all_diffs(ctx))
    eq(0, #vim.b[buf].jiejie_diff_expansion)
    local after = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    assert.is_true(after:find("+cached a", 1, true) == nil)
    assert.is_true(after:find("+fresh b", 1, true) == nil)

    jujutsu.cli = orig_cli
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("Jupdate reloads affected visible log buffers and marks hidden ones dirty", function()
    local commands = require("jiejie.commands")
    local context = require("jiejie.context")
    local api = require("jiejie.api")
    local jujutsu = require("jiejie.jujutsu")
    local dirty = require("jiejie.log_dirty_check")

    local orig_api_cli = api.cli
    local orig_reload = api.reload
    local orig_get_root = jujutsu.get_root

    local root_a = vim.fn.tempname()
    local root_b = vim.fn.tempname()
    vim.fn.mkdir(root_a, "p")
    vim.fn.mkdir(root_b, "p")
    jujutsu.get_root = function()
      return root_a
    end

    local reloaded_bufs = {}
    api.reload = function(ctx, cb)
      table.insert(reloaded_bufs, ctx.buf)
      if cb then
        cb(ctx)
      end
      return true
    end
    api.cli = function(_, cmd, opts)
      eq("workspace", cmd)
      eq({ "update-stale" }, opts.args)
      if opts.on_exit then
        opts.on_exit({ code = 0, stdout = "", stderr = "" })
      end
      return {}
    end

    vim.cmd("tabnew")
    local log_visible = vim.api.nvim_get_current_buf()
    vim.bo[log_visible].filetype = "jiejie"
    vim.b[log_visible].jiejie_root = root_a

    local log_hidden = vim.api.nvim_create_buf(false, true)
    vim.bo[log_hidden].filetype = "jiejie_oplog"
    vim.b[log_hidden].jiejie_root = root_a

    local log_other = vim.api.nvim_create_buf(false, true)
    vim.bo[log_other].filetype = "jiejie"
    vim.b[log_other].jiejie_root = root_b

    -- Focus a separate regular file window in the same tab
    vim.cmd("vsplit")
    local src_buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_win_set_buf(0, src_buf)

    commands.Jupdate({ fargs = {}, range = 0, count = 0 })
    vim.wait(100, function()
      return #reloaded_bufs >= 1
    end)

    eq({ log_visible }, reloaded_bufs)
    eq(true, dirty.dirty_check_content(log_hidden))
    eq(false, dirty.dirty_check_content(log_other))

    api.cli = orig_api_cli
    api.reload = orig_reload
    jujutsu.get_root = orig_get_root
    vim.cmd("tabclose!")
    for _, b in ipairs({ log_visible, log_hidden, log_other, src_buf }) do
      if vim.api.nvim_buf_is_valid(b) then
        vim.api.nvim_buf_delete(b, { force = true })
      end
    end
    context.remove_context(root_a)
    context.remove_context(root_b)
    vim.fn.delete(root_a, "rf")
    vim.fn.delete(root_b, "rf")
  end)

  it("parse_change parses cryptographic signature status (good, unknown, invalid, unsigned)", function()
    local parsers = require("jiejie.parsers")
    local base = "│ ○  tw\t†(empty) ‡signed commit⌠⌡∫∬∭∮∴twqqkoqtxpxvypunpwqvyyrxnyxyzqtw∵test@localhost∶∷commitid123∼∾1"

    eq("good", parsers.parse_change(base .. "∿ 🔒", 1).signature)
    eq("unknown", parsers.parse_change(base .. "∿ ⚠️", 1).signature)
    eq("invalid", parsers.parse_change(base .. "∿ 🚫", 1).signature)
    eq(nil, parsers.parse_change(base .. "∿", 1).signature)
    eq(nil, parsers.parse_change(base, 1).signature)
  end)

  it("Jsign and Junsign sign/unsign revisions and respect bang / immutability", function()
    local commands = require("jiejie.commands")
    local api = require("jiejie.api")
    local jujutsu = require("jiejie.jujutsu")
    local context = require("jiejie.context")

    local orig_api_cli = api.cli
    local orig_get_root = jujutsu.get_root
    local orig_get_context = context.get_context
    local calls = {}

    jujutsu.get_root = function()
      return "/tmp/repo"
    end
    context.get_context = function(root)
      return { root = root or "/tmp/repo" }
    end
    api.cli = function(_, cmd, opts)
      table.insert(calls, { cmd = cmd, args = opts.args })
      return {}
    end

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)

    commands.Jsign({ fargs = {}, bang = false })
    eq("sign", calls[1].cmd)
    eq({ "-r", "@" }, calls[1].args)

    commands.Jsign({ fargs = { "rev1", "rev2" }, bang = true })
    eq("sign", calls[2].cmd)
    eq({ "-r", "rev1", "-r", "rev2", "--ignore-immutable" }, calls[2].args)

    commands.Junsign({ fargs = {}, bang = false })
    eq("unsign", calls[3].cmd)
    eq({ "-r", "@" }, calls[3].args)

    commands.Junsign({ fargs = { "rev1" }, bang = true })
    eq("unsign", calls[4].cmd)
    eq({ "-r", "rev1", "--ignore-immutable" }, calls[4].args)

    -- Immutable change without force is aborted and notifies
    local notified = {}
    api.change_sign({ root = "/tmp/repo" }, { id = "abc", id_short = "ab", immutable = true, current_working_copy = false }, {
      force = false,
      on_notify = function(msg)
        table.insert(notified, msg)
      end,
    })
    eq(4, #calls)
    eq(1, #notified)

    api.cli = orig_api_cli
    jujutsu.get_root = orig_get_root
    context.get_context = orig_get_context
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("toggle_diff inserts diffs right under each file after mixed hide and show", function()
    local api = require("jiejie.api")
    local jujutsu = require("jiejie.jujutsu")
    local log_diff = require("jiejie.log_diff")
    local orig_cli = jujutsu.cli

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
      "○  ab\t†‡test⌠⌡∫∬∭∮∴abcdefghijklmnopqrstuvwxyz012345∵test@localhost∶∷commit1∼∾1",
      "│  M a.txt",
      "│  M b.txt",
      "○  cd\t†‡other⌠⌡∫∬∭∮∴zyxwvutsrqponmlkjihgfedcba543210∵test@localhost∶∷commit2∼∾1",
    })
    local ctx = { root = "/tmp", buf = buf }
    log_diff.setup_buffer(ctx)

    jujutsu.cli = function(_, _, opts)
      local filename = opts.args[4]
      vim.defer_fn(function()
        opts.on_exit({
          code = 0,
          stdout = string.format("diff --git a/%s b/%s\n@@ -1 +1 @@\n-old %s\n+new %s\n", filename, filename, filename, filename),
          stderr = "",
        })
      end, 5)
      return {}
    end

    local change = { id = "abcdefghijklmnopqrstuvwxyz012345", id_short = "ab", commit_id = "commit1", linenr = 1 }
    -- 1. Open diff for a.txt only
    api.toggle_diff(ctx, change, { file = { filename = "a.txt", modification = "M", linenr = 2 } })
    vim.wait(100, function()
      return vim.api.nvim_buf_line_count(buf) == 7
    end)

    -- 2. Toggle all diffs for the change (hides a.txt, opens b.txt)
    api.toggle_diff(ctx, change)
    vim.wait(100, function()
      return log_diff.diff_shown({ filename = "b.txt" }, change, ctx)
    end)

    eq({
      "○  ab\t†‡test⌠⌡∫∬∭∮∴abcdefghijklmnopqrstuvwxyz012345∵test@localhost∶∷commit1∼∾1",
      "│  M a.txt",
      "│  M b.txt",
      "@@ -1 +1 @@",
      "-old b.txt",
      "+new b.txt",
      "○  cd\t†‡other⌠⌡∫∬∭∮∴zyxwvutsrqponmlkjihgfedcba543210∵test@localhost∶∷commit2∼∾1",
    }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))

    -- 3. Toggle all diffs for the change a second time (hides b.txt, opens a.txt)
    api.toggle_diff(ctx, change)
    vim.wait(100, function()
      return log_diff.diff_shown({ filename = "a.txt" }, change, ctx)
    end)

    eq({
      "○  ab\t†‡test⌠⌡∫∬∭∮∴abcdefghijklmnopqrstuvwxyz012345∵test@localhost∶∷commit1∼∾1",
      "│  M a.txt",
      "@@ -1 +1 @@",
      "-old a.txt",
      "+new a.txt",
      "│  M b.txt",
      "○  cd\t†‡other⌠⌡∫∬∭∮∴zyxwvutsrqponmlkjihgfedcba543210∵test@localhost∶∷commit2∼∾1",
    }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))

    jujutsu.cli = orig_cli
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("log.template outputs format_short_signature(author) visibly and conceals real author.email() for parsing", function()
    local log = require("jiejie.log")
    local parsers = require("jiejie.parsers")
    assert.is_true(log.template:find("format_short_signature(author)", 1, true) ~= nil)
    assert.is_true(log.template:find('≁" ++ author.email()', 1, true) ~= nil)

    local parsed = parsers.parse_change(
      "│ ○  tw\t†‡msg⌠⌡∫∬∭∮∴twqqkoqtxpxvypunpwqvyyrxnyxyzqtw∵ Jane Doe≁jane@example.com∶∷commitid123∼∾1∿",
      1
    )
    eq("jane@example.com", parsed.email)
  end)

  it("cM merges @ with multiple user-entered change IDs as parents", function()
    local mappings = require("jiejie.log_buffer_mappings")
    local api = require("jiejie.api")
    local jujutsu = require("jiejie.jujutsu")

    local orig_input = vim.ui.input
    local orig_cli = jujutsu.cli
    local orig_change_new = api.change_new
    local merged_changes = nil

    vim.ui.input = function(_, cb)
      cb("aaa bbb ccc")
    end
    jujutsu.cli = function(_, cmd, opts)
      if cmd == "log" then
        local rev = opts.args[5]
        return {
          code = 0,
          stdout = "○  " .. rev .. "\t†‡msg⌠⌡∫∬∭∮∴" .. rev .. "fullid∵a@b≁a@b∶∷" .. rev .. "commit∼∾1∿\n",
          stderr = "",
        }
      end
      return { code = 0, stdout = "", stderr = "" }
    end
    api.change_new = function(_, opts)
      merged_changes = opts.changes
    end

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
      "@  aa\t†‡cur⌠⌡∫∬∭∮∴aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa∵a@b≁a@b∶∷commit1∼ current working copy∾1∿",
    })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })

    mappings.fns.cm({ with_action = 2 ^ 1 })({ ctx = { root = "/tmp", buf = buf } })
    assert.is_not_nil(merged_changes)
    eq(4, #merged_changes)
    eq("@", merged_changes[1].id)
    eq("aaafullid", merged_changes[2].id)
    eq("bbbfullid", merged_changes[3].id)
    eq("cccfullid", merged_changes[4].id)

    vim.ui.input = orig_input
    jujutsu.cli = orig_cli
    api.change_new = orig_change_new
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("syntax/jiejie.lua highlights conventional commits (type, scope, breaking, issue ref) and signatures", function()
    vim.cmd("syntax on")
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    local lines = {
      "○  tw\t†‡feat(api)!: drop old compat #42⌠ main⌡∫∬∭∮∴twqqkoqtxpxvypunpwqvyyrxnyxyzqtw∵ dev≁dev@example.com∶∷commitid123∼∾1∿ 🔒",
      "○  ab\t†‡fix!: crash on nil⌠⌡∫∬∭∮∴abqqkoqtxpxvypunpwqvyyrxnyxyzqtw∵ dev≁dev@example.com∶∷commitid456∼∾1∿ ⚠️",
      "○  cd\t†‡Plain commit message #7⌠⌡∫∬∭∮∴cdqqkoqtxpxvypunpwqvyyrxnyxyzqtw∵ dev≁dev@example.com∶∷commitid789∼∾1∿ 🚫",
    }
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].filetype = "jiejie"

    local function syn_at(lnum, substr)
      local s = lines[lnum]:find(substr, 1, true)
      assert(s, "substr not found: " .. substr)
      return vim.fn.synIDattr(vim.fn.synID(lnum, s, 1), "name")
    end

    eq("jiejieConventionalType", syn_at(1, "feat"))
    eq("jiejieConventionalScopeOpen", syn_at(1, "("))
    eq("jiejieConventionalScope", syn_at(1, "api"))
    eq("jiejieConventionalScopeClose", syn_at(1, ")"))
    eq("jiejieConventionalBreaking", syn_at(1, "!"))
    eq("jiejieConventionalColon", syn_at(1, ": "))
    eq("jiejieChangeMessage", syn_at(1, "drop"))
    eq("jiejieIssueRef", syn_at(1, "#42"))
    eq("jiejieBookmark", syn_at(1, "main"))
    eq("jiejieAuthorEmail", syn_at(1, "dev"))
    eq("jiejieSignatureGood", syn_at(1, "🔒"))

    eq("jiejieConventionalType", syn_at(2, "fix"))
    eq("jiejieConventionalBreaking", syn_at(2, "!"))
    eq("jiejieChangeMessage", syn_at(2, "crash"))
    eq("jiejieSignatureUnknown", syn_at(2, "⚠"))

    eq("jiejieChangeMessage", syn_at(3, "Plain"))
    eq("jiejieIssueRef", syn_at(3, "#7"))
    eq("jiejieSignatureInvalid", syn_at(3, "🚫"))

    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("[c and ]c navigate between inline diff hunks across files and changes", function()
    local mappings = require("jiejie.log_buffer_mappings")
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
      "○  ab\t†‡first⌠⌡∫∬∭∮∴abcdefghijklmnopqrstuvwxyz012345∵a@b≁a@b∶∷commit1∼∾1∿",
      "│  M a.txt",
      "@@ -1,2 +1,2 @@",
      "-old1",
      "+new1",
      "@@ -10,2 +10,2 @@",
      "-old2",
      "+new2",
      "│  M b.txt",
      "@@ -1 +1 @@",
      "-old3",
      "+new3",
    })
    local ctx = { root = "/tmp", buf = buf }
    local next_hunk = mappings.fns["]c"]({ search_downwards = true })
    local prev_hunk = mappings.fns["]c"]({ search_downwards = false })

    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    assert.is_true(next_hunk({ ctx = ctx }))
    eq(3, vim.api.nvim_win_get_cursor(0)[1])

    assert.is_true(next_hunk({ ctx = ctx }))
    eq(6, vim.api.nvim_win_get_cursor(0)[1])

    assert.is_true(next_hunk({ ctx = ctx }))
    eq(10, vim.api.nvim_win_get_cursor(0)[1])

    assert.is_false(next_hunk({ ctx = ctx }))
    eq(10, vim.api.nvim_win_get_cursor(0)[1])

    assert.is_true(prev_hunk({ ctx = ctx }))
    eq(6, vim.api.nvim_win_get_cursor(0)[1])

    assert.is_true(prev_hunk({ ctx = ctx }))
    eq(3, vim.api.nvim_win_get_cursor(0)[1])

    assert.is_false(prev_hunk({ ctx = ctx }))
    eq(3, vim.api.nvim_win_get_cursor(0)[1])

    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("conflicts parses resolve --list, navigates conflict markers with [x/]x, and opens 3-way merge view", function()
    local conflicts = require("jiejie.conflicts")
    local api = require("jiejie.api")
    local jujutsu = require("jiejie.jujutsu")

    -- 1. parse_resolve_list
    eq({
      { path = "lua/a.lua", description = "2-sided conflict" },
      { path = "src/b.lua", description = "2-sided conflict including 1 deletion" },
    }, conflicts.parse_resolve_list("lua/a.lua    2-sided conflict\nsrc/b.lua    2-sided conflict including 1 deletion\n"))

    -- 2. find_conflict_lines & jump_conflict ([x / ]x)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
      "normal line",
      "<<<<<<< Conflict 1 of 2",
      "%%%%%%% Changes from base",
      "+ours",
      "+++++++ Contents of side #2",
      "theirs",
      ">>>>>>> Conflict 1 of 2 ends",
      "middle",
      "<<<<<<< Conflict 2 of 2",
      "+++++++ side",
      ">>>>>>> Conflict 2 of 2 ends",
    })
    eq({ 2, 9 }, conflicts.find_conflict_lines(buf))
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    eq(2, conflicts.jump_conflict(1))
    eq(2, vim.api.nvim_win_get_cursor(0)[1])
    eq(9, conflicts.jump_conflict(1))
    eq(9, vim.api.nvim_win_get_cursor(0)[1])
    eq(nil, conflicts.jump_conflict(1))
    eq(2, conflicts.jump_conflict(-1))
    eq(2, vim.api.nvim_win_get_cursor(0)[1])

    -- 3. list_conflicts populates quickfix with all conflict marker lines in each file
    local root = vim.fn.tempname()
    vim.fn.mkdir(root, "p")
    vim.fn.writefile({
      "ok",
      "<<<<<<< Conflict 1 of 2",
      ">>>>>>> end 1",
      "middle",
      "<<<<<<< Conflict 2 of 2",
      ">>>>>>> end 2",
    }, root .. "/conflict.txt")

    local orig_cli = jujutsu.cli
    jujutsu.cli = function(_, cmd, opts)
      if cmd == "resolve" then
        vim.schedule(function()
          opts.on_exit({ code = 0, stdout = "conflict.txt    2-sided conflict\n", stderr = "" })
        end)
        return {}
      end
      return { code = 0, stdout = "", stderr = "" }
    end

    local listed = nil
    local last_resolve_args = nil
    jujutsu.cli = function(_, cmd, opts)
      if cmd == "resolve" then
        last_resolve_args = opts.args
        vim.schedule(function()
          opts.on_exit({ code = 0, stdout = "conflict.txt    2-sided conflict\nother.txt    2-sided conflict\n", stderr = "" })
        end)
        return {}
      end
      return { code = 0, stdout = "", stderr = "" }
    end

    conflicts.list_conflicts({ root = root }, {
      file = "conflict.txt",
      jump = false,
      on_done = function(entries)
        listed = entries
      end,
    })
    vim.wait(100, function()
      return listed ~= nil
    end)
    eq({ "--list", "conflict.txt" }, last_resolve_args)
    eq(1, #listed)
    local qf = vim.fn.getqflist()
    eq(2, #qf)
    eq(2, qf[1].lnum)
    eq("[1/2] 2-sided conflict", qf[1].text)
    eq(5, qf[2].lnum)
    eq("[2/2] 2-sided conflict", qf[2].text)
    -- With jump = false (:Jconflicts! / !dR), quickfix window should not be opened
    eq(0, vim.fn.getqflist({ winid = 0 }).winid)

    -- Verify :Jconflicts! via commands.Jconflicts also only prepopulates quickfix without opening it
    local commands = require("jiejie.commands")
    local context = require("jiejie.context")
    local orig_get_root = jujutsu.get_root
    local orig_get_context = context.get_context
    jujutsu.get_root = function()
      return root
    end
    context.get_context = function()
      return { root = root }
    end
    vim.fn.setqflist({}, "r", { items = {} })
    commands.Jconflicts({ fargs = {}, bang = true, name = "Jconflicts" })
    vim.wait(100, function()
      return #vim.fn.getqflist() > 0
    end)
    eq(3, #vim.fn.getqflist())
    eq(0, vim.fn.getqflist({ winid = 0 }).winid)
    jujutsu.get_root = orig_get_root
    context.get_context = orig_get_context

    -- 4. 3-way merge view opens ours | merge | theirs in a non-log window (keeping log window intact)
    local orig_adj = api.get_adjacent_changes
    local orig_obj_edit = api.object_edit
    api.get_adjacent_changes = function()
      return {
        { id = "oursid", id_short = "ou" },
        { id = "theirsid", id_short = "th" },
      }
    end
    api.object_edit = function(ctx, file_path, change, opts)
      local b = vim.api.nvim_create_buf(false, true)
      if change.id == "@" then
        vim.api.nvim_buf_set_lines(b, 0, -1, false, { "header", "<<<<<<< Conflict 1 of 1", ">>>>>>> end" })
      else
        vim.api.nvim_buf_set_lines(b, 0, -1, false, { "header", change.id })
      end
      if opts.edit_cmd == vim.cmd.e then
        vim.api.nvim_win_set_buf(0, b)
      else
        vim.cmd("rightbelow vsplit")
        vim.api.nvim_win_set_buf(0, b)
      end
      if opts.callback then
        opts.callback(vim.api.nvim_get_current_win())
      end
    end

    vim.cmd("tabnew")
    local log_win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(log_win, buf)
    vim.bo[buf].filetype = "jiejie"
    vim.cmd("rightbelow split")
    local normal_buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_win_set_buf(0, normal_buf)
    vim.api.nvim_set_current_win(log_win)

    conflicts.resolve({ root = root, buf = buf }, "conflict.txt", {
      change = { id = "@", id_short = "@", current_working_copy = true },
    })
    -- Log window must still show the log buffer and not be in diff mode
    eq(buf, vim.api.nvim_win_get_buf(log_win))
    eq(false, vim.wo[log_win].diff)
    local diff_wins = {}
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.wo[w].diff then
        table.insert(diff_wins, w)
      end
    end
    eq(3, #diff_wins)
    -- Center merge window should be focused and on line 2 (first conflict marker)
    eq(diff_wins[2], vim.api.nvim_get_current_win())
    eq(2, vim.api.nvim_win_get_cursor(diff_wins[2])[1])

    -- dq should be mapped on the merge window and close the other diff panes, keeping the focused merge window
    local has_dq = false
    for _, m in ipairs(vim.api.nvim_buf_get_keymap(vim.api.nvim_get_current_buf(), "n")) do
      if m.lhs == "dq" then
        has_dq = true
        m.callback()
        break
      end
    end
    eq(true, has_dq)
    eq(2, #vim.api.nvim_tabpage_list_wins(0)) -- log_win + center merge window
    eq(false, vim.wo[vim.api.nvim_get_current_win()].diff)

    vim.cmd("diffoff!")
    vim.cmd("tabclose!")
    jujutsu.cli = orig_cli
    api.get_adjacent_changes = orig_adj
    api.object_edit = orig_obj_edit
    vim.api.nvim_buf_delete(buf, { force = true })
    if vim.api.nvim_buf_is_valid(normal_buf) then
      vim.api.nvim_buf_delete(normal_buf, { force = true })
    end
    vim.fn.delete(root, "rf")
  end)

  it("api.focus_non_log_win skips other jiejie log windows when two logs are open", function()
    local api = require("jiejie.api")
    vim.cmd("tabnew")
    local log1_buf = vim.api.nvim_create_buf(false, true)
    vim.bo[log1_buf].filetype = "jiejie"
    local log1_win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(log1_win, log1_buf)

    vim.cmd("vsplit")
    local log2_buf = vim.api.nvim_create_buf(false, true)
    vim.bo[log2_buf].filetype = "jiejie_oplog"
    local log2_win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(log2_win, log2_buf)

    -- Navigating from log1 -> log2 and calling focus_non_log_win must NOT pick log1_win
    vim.api.nvim_set_current_win(log1_win)
    vim.api.nvim_set_current_win(log2_win)
    local target_win = api.focus_non_log_win()
    assert.is_true(target_win ~= log1_win and target_win ~= log2_win)

    -- If a normal window exists, focus_non_log_win picks it even when previous window is log1_win
    vim.api.nvim_set_current_win(log1_win)
    vim.api.nvim_set_current_win(log2_win)
    local reused = api.focus_non_log_win()
    eq(target_win, reused)

    vim.cmd("tabclose!")
    for _, b in ipairs({ log1_buf, log2_buf }) do
      if vim.api.nvim_buf_is_valid(b) then
        vim.api.nvim_buf_delete(b, { force = true })
      end
    end
  end)

  it("object_mappings navigates blob -> commit -> parent -> file/hunk -> status log", function()
    local object_mappings = require("jiejie.object_mappings")
    local api = require("jiejie.api")

    local orig_obj_edit = api.object_edit
    local orig_adj = api.get_adjacent_changes
    local orig_show_log = api.show_log
    local edits = {}
    local shown_logs = {}

    api.object_edit = function(_, file, change, opts)
      table.insert(edits, { file = file, change_id = change.id, opts = opts })
    end
    api.get_adjacent_changes = function()
      return { { id = "parent1_id", id_short = "p1" } }
    end
    api.show_log = function(_, opts)
      table.insert(shown_logs, opts)
    end

    -- 1. Blob buffer: C -> commit, ~ -> parent blob, - -> status log
    local blob_buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(blob_buf)
    local blob_url = { root = "/tmp", workspace = "default", revision = "rev123", path = "lua/app.lua" }
    object_mappings.setup_buffer(blob_buf, blob_url)

    local function call_map(buf, lhs)
      for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
        if m.lhs == lhs then
          vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(lhs, true, false, true), "x", false)
          return true
        end
      end
      return false
    end

    assert.is_true(call_map(blob_buf, "C"))
    eq(nil, edits[1].file)
    eq("rev123", edits[1].change_id)

    assert.is_true(call_map(blob_buf, "~"))
    eq("lua/app.lua", edits[2].file)
    eq("parent1_id", edits[2].change_id)

    -- 2. Commit buffer: <CR> on summary line & inside diff hunk opens file at revision (+ hunk)
    local commit_buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(commit_buf)
    vim.api.nvim_buf_set_lines(commit_buf, 0, -1, false, {
      "Commit ID: commit123",
      "M lua/app.lua",
      "diff --git a/lua/app.lua b/lua/app.lua",
      "@@ -10,2 +20,3 @@",
      " ctx",
      "+added",
    })
    local commit_url = { root = "/tmp", workspace = "default", revision = "rev123" }
    object_mappings.setup_buffer(commit_buf, commit_url)

    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    assert.is_true(call_map(commit_buf, "<CR>"))
    eq("lua/app.lua", edits[3].file)
    eq("rev123", edits[3].change_id)
    eq(nil, edits[3].opts.hunk)

    vim.api.nvim_win_set_cursor(0, { 6, 0 })
    assert.is_true(call_map(commit_buf, "<CR>"))
    eq("lua/app.lua", edits[4].file)
    eq(20, edits[4].opts.hunk.end_line)
    eq(1, edits[4].opts.hunk.cursor_offset)

    -- ]c / [c and ]m / [m inside commit buffer
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    assert.is_true(call_map(commit_buf, "]m"))
    eq(3, vim.api.nvim_win_get_cursor(0)[1])
    assert.is_true(call_map(commit_buf, "]c"))
    eq(4, vim.api.nvim_win_get_cursor(0)[1])
    assert.is_true(call_map(commit_buf, "[c"))
    eq(4, vim.api.nvim_win_get_cursor(0)[1]) -- stays when no prev hunk

    -- C in commit buffer reuses existing status log window via context.get_context(url.root)
    api.show_log = orig_show_log
    local context = require("jiejie.context")
    vim.cmd("tabnew")
    local log_buf = vim.api.nvim_create_buf(false, true)
    vim.bo[log_buf].filetype = "jiejie"
    local log_win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(log_win, log_buf)
    local repo_ctx = context.get_context("/tmp")
    repo_ctx.bufs = { log = log_buf }
    context.set_context(repo_ctx)

    vim.cmd("rightbelow vsplit")
    local c_win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(c_win, commit_buf)
    assert.is_true(call_map(commit_buf, "C"))
    eq(log_win, vim.api.nvim_get_current_win())
    eq(2, #vim.api.nvim_tabpage_list_wins(0))

    vim.cmd("tabclose!")
    context.remove_context("/tmp")
    if vim.api.nvim_buf_is_valid(log_buf) then
      vim.api.nvim_buf_delete(log_buf, { force = true })
    end

    api.object_edit = orig_obj_edit
    api.get_adjacent_changes = orig_adj
    api.show_log = orig_show_log
    vim.api.nvim_buf_delete(blob_buf, { force = true })
    vim.api.nvim_buf_delete(commit_buf, { force = true })
  end)

  it("Jj toggle and Jj! toggle log, oplog, and evolog windows", function()
    local commands = require("jiejie.commands")
    local context = require("jiejie.context")
    local buffer = require("jiejie.buffer")
    local jujutsu = require("jiejie.jujutsu")

    local orig_get_root = jujutsu.get_root
    local orig_get_context = context.get_context
    local orig_focus = buffer.focus

    local root = "/tmp/jiejie_toggle_test"
    jujutsu.get_root = function()
      return root
    end

    vim.cmd("tabnew")
    local main_win = vim.api.nvim_get_current_win()
    local log_buf = vim.api.nvim_create_buf(false, true)
    local oplog_buf = vim.api.nvim_create_buf(false, true)
    local ctx = { root = root, bufs = { log = log_buf, oplog = oplog_buf } }
    context.get_context = function()
      return ctx
    end

    local focus_calls = {}
    buffer.focus = function(c, opts)
      table.insert(focus_calls, opts.buffer_type)
      vim.cmd("rightbelow split")
      local b = opts.buffer_type == buffer.BUFFER_TYPE.OPLOG and oplog_buf or log_buf
      vim.api.nvim_win_set_buf(0, b)
      return c
    end

    -- :Jj toggle opens log when hidden, then closes it when visible
    commands.Jj({ fargs = { "toggle" }, smods = {}, bang = false, range = 0, line1 = 1, line2 = 1 })
    eq({ buffer.BUFFER_TYPE.LOG }, focus_calls)
    eq(2, #vim.api.nvim_tabpage_list_wins(0))

    commands.Jj({ fargs = { "toggle" }, smods = {}, bang = false, range = 0, line1 = 1, line2 = 1 })
    eq(1, #vim.api.nvim_tabpage_list_wins(0))
    eq(main_win, vim.api.nvim_get_current_win())

    -- :Jj! (bang with no args) toggles log, and :Jj! oplog toggles oplog
    commands.Jj({ fargs = {}, smods = {}, bang = true, range = 0, line1 = 1, line2 = 1 })
    eq(2, #vim.api.nvim_tabpage_list_wins(0))
    commands.Jj({ fargs = {}, smods = {}, bang = true, range = 0, line1 = 1, line2 = 1 })
    eq(1, #vim.api.nvim_tabpage_list_wins(0))

    commands.Jj({ fargs = { "oplog" }, smods = {}, bang = true, range = 0, line1 = 1, line2 = 1 })
    eq(3, #focus_calls)
    eq(buffer.BUFFER_TYPE.OPLOG, focus_calls[3])
    eq(2, #vim.api.nvim_tabpage_list_wins(0))
    commands.Jj({ fargs = { "oplog" }, smods = {}, bang = true, range = 0, line1 = 1, line2 = 1 })
    eq(1, #vim.api.nvim_tabpage_list_wins(0))

    vim.cmd("tabclose!")
    jujutsu.get_root = orig_get_root
    context.get_context = orig_get_context
    buffer.focus = orig_focus
    for _, b in ipairs({ log_buf, oplog_buf }) do
      if vim.api.nvim_buf_is_valid(b) then
        vim.api.nvim_buf_delete(b, { force = true })
      end
    end
  end)

  it("API methods return (nil, err) / (false, err) following Lua convention", function()
    local system = require("jiejie.system")
    local parsers = require("jiejie.parsers")
    local api = require("jiejie.api")

    -- system.exec returns (nil, err) on non-zero exit when error_on_failure ~= false
    local res, sys_err = system.exec({ root = "/tmp" }, "false")
    eq(nil, res)
    assert.is_not_nil(sys_err)

    -- parsers.parse_url returns (nil, err) for non-existent directory root
    local url, url_err = parsers.parse_url("jiejie:///nonexistent_jiejie_dir_12345/.jj/default/log/index")
    eq(nil, url)
    assert.is_not_nil(url_err)

    -- api.object_read returns (false, err) when buffer is not modifiable
    local ro_buf = vim.api.nvim_create_buf(false, true)
    vim.bo[ro_buf].modifiable = false
    local ok, read_err = api.object_read({ root = "/tmp" }, "file.txt", api.construct_dummy_change("@"), { buf = ro_buf })
    eq(false, ok)
    assert.is_not_nil(read_err)
    vim.api.nvim_buf_delete(ro_buf, { force = true })
  end)

  it("api.remote_* manages git remotes (list, add, rename, set-url, remove)", function()
    local api = require("jiejie.api")
    local jujutsu = require("jiejie.jujutsu")
    local orig_cli = jujutsu.cli
    local calls = {}

    jujutsu.cli = function(_, cmd, opts)
      table.insert(calls, { cmd = cmd, args = opts.args })
      if opts.args[1] == "remote" and opts.args[2] == "list" then
        vim.schedule(function()
          opts.on_exit({
            code = 0,
            stdout = "origin git@github.com:org/repo.git\nupstream https://github.com/up/repo.git\n",
            stderr = "",
          })
        end)
      elseif opts.on_exit then
        opts.on_exit({ code = 0, stdout = "", stderr = "" })
      end
      return {}
    end

    local ctx = { root = "/tmp" }
    local remotes = nil
    api.remote_list(ctx, function(list)
      remotes = list
    end)
    vim.wait(100, function()
      return remotes ~= nil
    end)
    eq({
      { name = "origin", url = "git@github.com:org/repo.git" },
      { name = "upstream", url = "https://github.com/up/repo.git" },
    }, remotes)

    local notes = {}
    local on_notify = function(msg)
      table.insert(notes, msg)
    end
    api.remote_add(ctx, "fork", "git@github.com:me/repo.git", { on_notify = on_notify })
    api.remote_rename(ctx, "fork", "mine", { on_notify = on_notify })
    api.remote_set_url(ctx, "mine", "https://github.com/me/repo.git", { on_notify = on_notify })
    api.remote_remove(ctx, "mine", { on_notify = on_notify })

    vim.wait(100, function()
      return #notes >= 4
    end)
    eq({ "remote", "add", "fork", "git@github.com:me/repo.git" }, calls[2].args)
    eq({ "remote", "rename", "fork", "mine" }, calls[3].args)
    eq({ "remote", "set-url", "mine", "https://github.com/me/repo.git" }, calls[4].args)
    eq({ "remote", "remove", "mine" }, calls[5].args)
    eq(4, #notes)

    jujutsu.cli = orig_cli
  end)
end)
