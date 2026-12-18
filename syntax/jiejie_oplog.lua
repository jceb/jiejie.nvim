local syn = require("jiejie.syntax")
if not syn.begin() then
  return
end

syn.define_header_section([[\S\+]])

syn.match("jiejieElided", [[^\~  .*$]])

syn.region("jiejieChangeSection", {
  start = [[^[ ╭╮├┤╰─╯│┬┴┼~]*[@×◆○][ ╭╮├┤╰─╯│┬┴┼~]*  \+]],
  ["end"] = [[^\%([ ╭╮├┤╰─╯│┬┴┼~]*[@×◆○][ ╭╮├┤╰─╯│┬┴┼~]*  \+\)\@=]],
  fold = true,
})
syn.match("jiejieChangeGraph", "[ ╭╮├┤╰─╯│┬┴┼~]*  \\+", {
  contained = true,
  nextgroup = { "jiejieOperationId", "jiejieArgs" },
  skipwhite = true,
})
syn.match("jiejieChangeGraphHead", "^[ ╭╮├┤╰─╯│┬┴┼~]*", {
  contained = true,
  containedin = "jiejieChangeSection",
  nextgroup = {
    "jiejieChangeStatusMutable",
    "jiejieChangeStatusCurrent",
    "jiejieChangeStatusConflict",
    "jiejieChangeStatusImmutable",
  },
})
syn.match("jiejieChangeStatusMutable", "○", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieChangeStatusCurrent", "@", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieChangeStatusConflict", "×", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieChangeStatusImmutable", "◆", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieOperationId", "[a-z0-9]\\+", { contained = true, nextgroup = "jiejieAuthorEmail", skipwhite = true })
syn.match("jiejieAuthorEmail", "[^ ]\\+", { contained = true, nextgroup = "jiejieDuration", skipwhite = true })
syn.match("jiejieDuration", ".\\+$", { contained = true })

syn.match("jiejieArgs", "args: ", {
  contained = true,
  containedin = "jiejieChangeSection",
  nextgroup = "jiejieArgument",
})
syn.match("jiejieArgument", ".\\+$", { contained = true })

syn.match("jiejieChange", [[ \%([-+] \)\@=]], {
  contained = true,
  containedin = "jiejieChangeSection",
  nextgroup = { "jiejieChangeDelete", "jiejieChangeAdd" },
})
syn.match("jiejieChangeDelete", "-", { contained = true, nextgroup = "jiejieChangeIdShort", skipwhite = true })
syn.match("jiejieChangeAdd", "+", { contained = true, nextgroup = "jiejieChangeIdShort", skipwhite = true })
syn.match("jiejieChangeIdShort", [=[[a-z0-9]\+\(\/[0-9]\+\)\?]=], {
  contained = true,
  nextgroup = "jiejieCommitId",
  skipwhite = true,
})
syn.match("jiejieCommitId", "[a-z0-9]\\+", {
  contained = true,
  nextgroup = {
    "jiejieChangeHidden",
    "jiejieChangeEmpty",
    "jiejieChangeStatusConflict",
    "jiejieChangeMessageEmpty",
    "jiejieConventionalType",
    "jiejieChangeMessage",
  },
  skipwhite = true,
})
syn.match("jiejieChangeHidden", "hidden", {
  contained = true,
  nextgroup = {
    "jiejieChangeEmpty",
    "jiejieChangeStatusConflict",
    "jiejieChangeMessageEmpty",
    "jiejieConventionalType",
    "jiejieChangeMessage",
  },
  skipwhite = true,
})
syn.match("jiejieChangeEmpty", "(empty)", {
  contained = true,
  nextgroup = { "jiejieChangeStatusConflict", "jiejieChangeMessageEmpty", "jiejieConventionalType", "jiejieChangeMessage" },
  skipwhite = true,
})
syn.match("jiejieChangeStatusConflict", "(conflict)", {
  contained = true,
  nextgroup = { "jiejieChangeMessageEmpty", "jiejieConventionalType", "jiejieChangeMessage" },
  skipwhite = true,
})
syn.match("jiejieChangeMessageEmpty", "(no description set)", { contained = true })
syn.match("jiejieChangeMessage", ".\\+", { contained = true, contains = { "jiejieIssueRef" } })
syn.define_conventional_commit("jiejieChangeMessage")

syn.region("jiejieFileSection", {
  start = [[^\%([ ╭╮├┤╰─╯│┬┴┼~]*[╭╮├┤╰─╯│┬┴┼~][ ╭╮├┤╰─╯│┬┴┼~]*  \+\|   \+\)[MADRC] ]],
  ["end"] = [[^\%([╭╮├┤╰─╯│┬┴┼~@×◆○][^@]\|   \+[MADRC] \)\@=]],
  containedin = "jiejieChangeSection",
  contained = true,
})
syn.match("jiejieFileGraph", [[^\%([ ╭╮├┤╰─╯│┬┴┼~]*[╭╮├┤╰─╯│┬┴┼~][ ╭╮├┤╰─╯│┬┴┼~]*  \+\|   \+\)]], {
  contained = true,
  containedin = "jiejieFileSection",
  nextgroup = { "jiejieFileModified", "jiejieFileDeleted", "jiejieFileAdded", "jiejieFileRenamed", "jiejieFileCopied" },
})
for group, pat in pairs({
  jiejieFileModified = "M",
  jiejieFileDeleted = "D",
  jiejieFileAdded = "A",
  jiejieFileRenamed = "R",
  jiejieFileCopied = "C",
}) do
  syn.match(group, pat, { contained = true, nextgroup = "jiejieFilename", skipwhite = true })
end
syn.match("jiejieFilename", ".\\+$", { contained = true, nextgroup = "jiejieHunkSection", skipnl = true })

syn.links(syn.HEADER_LINKS)
syn.links(syn.FILE_LINKS)
syn.links(syn.CONVENTIONAL_LINKS)
syn.links({
  jiejieChangeStatusConflict = "Error",
  jiejieChangeStatusCurrent = "Todo",
  jiejieChangeStatusMutable = "Normal",
  jiejieChangeAdd = "Added",
  jiejieChangeDelete = "Removed",
  jiejieChangeId = "Identifier",
  jiejieCommitId = "Keyword",
  jiejieOperationId = "Macro",
  jiejieAuthorEmail = "Special",
  jiejieDuration = "NonText",
  jiejieArgument = "TypeDef",
  jiejieArgs = "NonText",
  jiejieChangeHidden = "NonText",
  jiejieElided = "NonText",
})

syn.finish("jiejie_oplog")
