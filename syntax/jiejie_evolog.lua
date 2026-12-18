local syn = require("jiejie.syntax")
if not syn.begin() then
  return
end

syn.include_diff()
syn.define_header_section("[^ ]\\+")

syn.match("jiejieElided", [[^\~  .*$]])

syn.region("jiejieChangeSection", {
  start = [[^[ ╭╮├┤╰─╯│┬┴┼~]*[@×◆○][ ╭╮├┤╰─╯│┬┴┼~]*  \+]],
  ["end"] = [[^\%([ ╭╮├┤╰─╯│┬┴┼~]*[@×◆○][ ╭╮├┤╰─╯│┬┴┼~]*  \+\)\@=]],
  fold = true,
})
syn.match("jiejieChangeGraph", "[ ╭╮├┤╰─╯│┬┴┼~]*  \\+", {
  contained = true,
  nextgroup = "jiejieChangeId",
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
    "jiejieChangeMessageEmpty",
    "jiejieOp",
  },
  skipwhite = true,
})
syn.match("jiejieChangeStatusMutable", "○", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieChangeStatusCurrent", "@", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieChangeStatusConflict", "×", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieChangeStatusImmutable", "◆", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieChangeId", [=[[a-z0-9]\+\%(\/[0-9]\+\)\?]=], {
  contained = true,
  nextgroup = "jiejieAuthorEmail",
  skipwhite = true,
})
syn.match("jiejieAuthorEmail", [[\S\+]], { contained = true, nextgroup = "jiejieDate", skipwhite = true })
syn.match("jiejieDate", "[0-9-]\\+ [0-9:]\\+", { contained = true, nextgroup = "jiejieBookmark", skipwhite = true })
syn.match("jiejieBookmark", [[\( \S\+\)\?\ze [a-z0-9]\+]], {
  contained = true,
  nextgroup = "jiejieCommitId",
  skipwhite = true,
})
syn.match("jiejieCommitId", "[a-z0-9]\\+", { contained = true, nextgroup = "jiejieChangeHidden", skipwhite = true })
syn.match("jiejieChangeHidden", [[\((hidden)\)\?$]], { contained = true })

syn.match("jiejieChangeMessageEmpty", [[\((empty) \)\?(no description set)$]], { contained = true })
syn.match("jiejieOp", "-- operation", { contained = true, nextgroup = "jiejieOperationId", skipwhite = true })
syn.match("jiejieOperationId", "[a-z0-9]\\+", { contained = true, nextgroup = "jiejieOperation", skipwhite = true })
syn.match("jiejieOperation", ".\\+", { contained = true })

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
syn.region("jiejieHunkSection", {
  start = [[^\%(@@\+ -\|Binary files \)\@=]],
  ["end"] = [[^\%([╭╮├┤╰─╯│┬┴┼~@×◆○][^@]\|   \+[MADRC] \)\@=]],
  contains = { "diffLine", "diffRemoved", "diffAdded", "diffNoEOL", "diffBDiffer" },
  contained = true,
  fold = true,
})

syn.links(syn.HEADER_LINKS)
syn.links(syn.FILE_LINKS)
syn.links({
  jiejieChangeEmpty = "String",
  jiejieChangeMessage = "Normal",
  jiejieChangeMessageEmpty = "String",
  jiejieChangeStatusConflict = "Error",
  jiejieChangeStatusCurrent = "Todo",
  jiejieChangeStatusMutable = "Normal",
  jiejieChangeStatusImmutable = "Constant",
  jiejieChangeHidden = "NonText",
  jiejieElided = "NonText",
  jiejieOp = "NonText",
  jiejieChangeId = "Identifier",
  jiejieCommitId = "Keyword",
  jiejieOperationId = "Macro",
  jiejieAuthorEmail = "Special",
  jiejieDate = "Special",
})

syn.finish("jiejie_evolog")
